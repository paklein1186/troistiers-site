-- Chantiers, étape 1 du pont : rapprochement des identités (handbook du 8/12, « Le pont », lancement une seule fois).
--
-- Personnes : chaque code de personne du Pilote (alias_personnes) est relié à un compte ChangeTheGame. Le site propose
-- des candidats (membres de la guilde lus chez CTG, personnes déjà connues de la base) avec un score ; la coordination
-- valide, choisit un autre compte, ou note « sans compte ». Rien n'est écrit dans ChangeTheGame.
-- Une personne qui ne s'est jamais connectée au site n'a pas encore de fiche ici : on garde son identifiant CTG, et
-- le lien se fait tout seul le jour où elle se connecte (déclencheur sur personnes).
--
-- Lieux et organisations : chaque nom cité (lieu des missions du Pilote, entités « sans fiche » des projets) est relié
-- à une fiche : guilde ou organisation (company) de ChangeTheGame, ou lieu de Space2 ; ou noté « sans fiche ».
-- Une entité reliée à une guilde ou une organisation CTG met à jour les liens « sans fiche » des projets.

ALTER TABLE public.alias_personnes
  ADD COLUMN ctg_user_id uuid,                       -- compte CTG choisi (la fiche personnes peut ne pas exister encore)
  ADD COLUMN ctg_nom text,
  ADD COLUMN statut text NOT NULL DEFAULT 'a_valider'
    CHECK (statut IN ('a_valider', 'valide', 'sans_compte')),
  ADD COLUMN candidats jsonb NOT NULL DEFAULT '[]'::jsonb,   -- [{id, nom, score, raison}], du plus probable au moins probable
  ADD COLUMN propose_le timestamptz,
  ADD COLUMN decide_par uuid REFERENCES public.personnes(id),
  ADD COLUMN decide_le timestamptz,
  ADD COLUMN motif text;
UPDATE public.alias_personnes SET statut = 'valide', ctg_user_id = personne_id WHERE personne_id IS NOT NULL;

CREATE TABLE public.alias_entites (
  cle text PRIMARY KEY,                              -- nom normalisé (minuscules, espaces réduits)
  libelle text NOT NULL,
  type_entite text NOT NULL DEFAULT 'lieu' CHECK (type_entite IN ('lieu', 'organisation')),
  occurrences jsonb NOT NULL DEFAULT '[]'::jsonb,    -- [{projet, titre, role}] : où le nom est cité
  statut text NOT NULL DEFAULT 'a_valider' CHECK (statut IN ('a_valider', 'valide', 'sans_fiche')),
  cible text CHECK (cible IN ('ctg_guild', 'ctg_company', 'space2_lieu')),
  cible_id text,
  cible_nom text,
  candidats jsonb NOT NULL DEFAULT '[]'::jsonb,      -- [{cible, id, nom, score, raison}]
  propose_le timestamptz,
  decide_par uuid REFERENCES public.personnes(id),
  decide_le timestamptz,
  motif text,
  CHECK ((statut = 'valide') = (cible IS NOT NULL AND cible_id IS NOT NULL))
);
ALTER TABLE public.alias_entites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.alias_entites FROM anon, authenticated;

CREATE FUNCTION public.cle_entite(p_nom text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT nullif(lower(regexp_replace(trim(COALESCE(p_nom, '')), '\s+', ' ', 'g')), '');
$$;

-- Recenser les noms cités : lieu des missions (territoire des projets venus d'un Pilote) et entités « sans fiche ».
CREATE FUNCTION public.recenser_entites()
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n int;
BEGIN
  WITH cites AS (
    SELECT public.cle_entite(p.territoire) AS cle, trim(p.territoire) AS libelle, 'lieu' AS type_entite,
           jsonb_build_object('projet', p.id, 'titre', p.titre, 'role', 'lieu_concerne') AS occ
    FROM public.projets p WHERE p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL AND public.cle_entite(p.territoire) IS NOT NULL
    UNION ALL
    SELECT public.cle_entite(e.entite_nom), trim(e.entite_nom),
           CASE WHEN e.role = 'lieu_concerne' THEN 'lieu' ELSE 'organisation' END,
           jsonb_build_object('projet', p.id, 'titre', p.titre, 'role', e.role)
    FROM public.projet_entites e JOIN public.projets p ON p.id = e.projet_id WHERE e.entite_ctg = 'AUTRE'
  ), groupes AS (
    SELECT cle, min(libelle) AS libelle, min(type_entite) AS type_entite, jsonb_agg(DISTINCT occ) AS occurrences
    FROM cites WHERE cle IS NOT NULL GROUP BY cle
  )
  INSERT INTO public.alias_entites (cle, libelle, type_entite, occurrences)
  SELECT cle, libelle, type_entite, occurrences FROM groupes
  ON CONFLICT (cle) DO UPDATE SET occurrences = EXCLUDED.occurrences;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;

-- Tout ce qu'il faut à la page de rapprochement (coordination) : codes de personnes avec leur nombre de tâches,
-- entités citées, personnes déjà connues de la base (candidats possibles).
CREATE FUNCTION public.identites_a_rapprocher(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  PERFORM public.recenser_entites();
  RETURN jsonb_build_object(
    'personnes', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'source', a.source, 'alias', a.alias, 'libelle', a.libelle, 'statut', a.statut,
        'personne_id', a.personne_id, 'ctg_user_id', a.ctg_user_id, 'ctg_nom', COALESCE(p.nom, a.ctg_nom),
        'candidats', a.candidats, 'motif', a.motif,
        'taches', (SELECT count(*) FROM public.taches t WHERE a.alias = ANY (t.responsables_alias)
                     OR (a.personne_id IS NOT NULL AND a.personne_id = ANY (t.responsables))))
        ORDER BY a.statut <> 'a_valider', a.source, a.alias), '[]'::jsonb)
      FROM public.alias_personnes a LEFT JOIN public.personnes p ON p.id = a.personne_id),
    'entites', (SELECT COALESCE(jsonb_agg(to_jsonb(e) - 'decide_par' ORDER BY e.statut <> 'a_valider', e.libelle), '[]'::jsonb)
                FROM public.alias_entites e),
    'connues', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', p.id, 'nom', p.nom) ORDER BY p.nom), '[]'::jsonb)
                FROM public.personnes p WHERE p.nom IS NOT NULL));
END;
$$;

-- Enregistrer les candidats calculés par le site (jamais sur une ligne déjà tranchée).
CREATE FUNCTION public.proposer_identites(p_personnes jsonb, p_entites jsonb, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE np int; ne int;
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  UPDATE public.alias_personnes a SET candidats = x.candidats, propose_le = now()
  FROM jsonb_to_recordset(COALESCE(p_personnes, '[]'::jsonb)) AS x(source text, alias text, candidats jsonb)
  WHERE a.source = x.source AND a.alias = x.alias AND a.statut = 'a_valider';
  GET DIAGNOSTICS np = ROW_COUNT;
  UPDATE public.alias_entites e SET candidats = x.candidats, propose_le = now()
  FROM jsonb_to_recordset(COALESCE(p_entites, '[]'::jsonb)) AS x(cle text, candidats jsonb)
  WHERE e.cle = x.cle AND e.statut = 'a_valider';
  GET DIAGNOSTICS ne = ROW_COUNT;
  RETURN jsonb_build_object('personnes', np, 'entites', ne);
END;
$$;

-- Trancher un code de personne : un compte CTG (p_ctg_user_id), « sans compte » (p_sans_compte), ou remettre à valider.
CREATE FUNCTION public.trancher_identite_personne(p_source text, p_alias text, p_ctg_user_id uuid, p_ctg_nom text,
                                                  p_sans_compte boolean DEFAULT false, p_motif text DEFAULT NULL,
                                                  p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_statut text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.alias_personnes WHERE source = p_source AND alias = p_alias) THEN
    RAISE EXCEPTION 'code inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  IF p_ctg_user_id IS NOT NULL THEN
    v_statut := 'valide';
    UPDATE public.alias_personnes SET statut = 'valide', ctg_user_id = p_ctg_user_id, ctg_nom = nullif(trim(p_ctg_nom), ''),
      motif = NULL, decide_par = v_acteur, decide_le = now()
    WHERE source = p_source AND alias = p_alias;
    IF EXISTS (SELECT 1 FROM public.personnes WHERE id = p_ctg_user_id) THEN
      PERFORM public.relier_alias(p_source, p_alias, p_ctg_user_id, NULL, p_acteur);
    ELSE
      UPDATE public.alias_personnes SET personne_id = NULL WHERE source = p_source AND alias = p_alias;
    END IF;
  ELSE
    v_statut := CASE WHEN p_sans_compte THEN 'sans_compte' ELSE 'a_valider' END;
    UPDATE public.alias_personnes SET statut = v_statut, ctg_user_id = NULL, ctg_nom = NULL, personne_id = NULL,
      motif = CASE WHEN p_sans_compte THEN nullif(trim(p_motif), '') END, decide_par = v_acteur, decide_le = now()
    WHERE source = p_source AND alias = p_alias;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'identite_personne_' || v_statut, 'alias', p_source || ':' || p_alias, NULL,
                       jsonb_build_object('ctg_user_id', p_ctg_user_id));
  RETURN v_statut;
END;
$$;

-- Le jour où une personne reliée d'avance se connecte au site, son code de Pilote se relie tout seul (même effet que
-- relier_alias : responsables des tâches importées).
CREATE FUNCTION public.relier_alias_en_attente()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE a record;
BEGIN
  FOR a IN SELECT source, alias FROM public.alias_personnes WHERE ctg_user_id = NEW.id AND statut = 'valide' AND personne_id IS NULL LOOP
    PERFORM set_config('tt.import', 'oui', true);   -- la copie du Pilote est en lecture seule hors import
    UPDATE public.alias_personnes SET personne_id = NEW.id WHERE source = a.source AND alias = a.alias;
    UPDATE public.taches t SET
      responsables = (SELECT ARRAY(SELECT DISTINCT unnest(t.responsables || NEW.id))),
      responsables_alias = array_remove(t.responsables_alias, a.alias),
      responsable = COALESCE(t.responsable, NEW.id)
    FROM public.projets p
    WHERE p.id = t.projet_id AND a.alias = ANY (t.responsables_alias) AND COALESCE(p.source_pilote, p.ref_externe) = a.source;
    PERFORM public.equiper_pilote(a.source);
    PERFORM set_config('tt.import', '', true);
    PERFORM public.noter(NULL, 'systeme', 'alias_relie_a_la_connexion', 'alias', a.source || ':' || a.alias, NULL,
                         jsonb_build_object('personne', NEW.id));
  END LOOP;
  RETURN NEW;
END;
$$;
CREATE TRIGGER personnes_relier_alias AFTER INSERT ON public.personnes
  FOR EACH ROW EXECUTE FUNCTION public.relier_alias_en_attente();

-- Trancher une entité : une fiche (guilde ou organisation CTG, lieu Space2), « sans fiche », ou remettre à valider.
CREATE FUNCTION public.trancher_identite_entite(p_cle text, p_cible text, p_cible_id text, p_cible_nom text,
                                                p_sans_fiche boolean DEFAULT false, p_motif text DEFAULT NULL,
                                                p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        e public.alias_entites;
        v_statut text;
BEGIN
  SELECT * INTO e FROM public.alias_entites WHERE cle = p_cle;
  IF NOT FOUND THEN RAISE EXCEPTION 'entité inconnue' USING ERRCODE = 'no_data_found'; END IF;
  IF p_cible IS NOT NULL THEN
    IF p_cible NOT IN ('ctg_guild', 'ctg_company', 'space2_lieu') OR nullif(trim(p_cible_id), '') IS NULL THEN
      RAISE EXCEPTION 'fiche incomplète' USING ERRCODE = 'check_violation';
    END IF;
    v_statut := 'valide';
    UPDATE public.alias_entites SET statut = 'valide', cible = p_cible, cible_id = trim(p_cible_id),
      cible_nom = nullif(trim(p_cible_nom), ''), motif = NULL, decide_par = v_acteur, decide_le = now()
    WHERE cle = p_cle;
    -- Les liens « sans fiche » des projets portant ce nom pointent désormais vers la guilde ou l'organisation CTG.
    IF p_cible IN ('ctg_guild', 'ctg_company') AND trim(p_cible_id) ~ '^[A-Za-z0-9_-]{1,64}$' THEN
      UPDATE public.projet_entites pe SET entite_ctg = CASE p_cible WHEN 'ctg_guild' THEN 'GUILD' ELSE 'COMPANY' END,
        entite_id = trim(p_cible_id), entite_nom = left(COALESCE(nullif(trim(p_cible_nom), ''), pe.entite_nom), 120)
      WHERE pe.entite_ctg = 'AUTRE' AND public.cle_entite(pe.entite_nom) = p_cle
        AND NOT EXISTS (SELECT 1 FROM public.projet_entites autre
                        WHERE autre.projet_id = pe.projet_id AND autre.role = pe.role
                          AND autre.entite_ctg = CASE p_cible WHEN 'ctg_guild' THEN 'GUILD' ELSE 'COMPANY' END
                          AND autre.entite_id = trim(p_cible_id));
    END IF;
  ELSE
    v_statut := CASE WHEN p_sans_fiche THEN 'sans_fiche' ELSE 'a_valider' END;
    UPDATE public.alias_entites SET statut = v_statut, cible = NULL, cible_id = NULL, cible_nom = NULL,
      motif = CASE WHEN p_sans_fiche THEN nullif(trim(p_motif), '') END, decide_par = v_acteur, decide_le = now()
    WHERE cle = p_cle;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'identite_entite_' || v_statut, 'entite', p_cle, to_jsonb(e) - 'occurrences',
                       jsonb_build_object('cible', p_cible, 'cible_id', p_cible_id));
  RETURN v_statut;
END;
$$;

-- Pour les étapes suivantes du pont : l'identifiant CTG d'un code de personne (validé), connecté ou pas encore.
CREATE FUNCTION public.compte_ctg_du_code(p_source text, p_alias text)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(personne_id, ctg_user_id) FROM public.alias_personnes
  WHERE source = p_source AND alias = p_alias AND statut = 'valide';
$$;

REVOKE ALL ON FUNCTION public.recenser_entites(), public.relier_alias_en_attente(), public.compte_ctg_du_code(text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.compte_ctg_du_code(text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.identites_a_rapprocher(uuid), public.proposer_identites(jsonb, jsonb, uuid),
  public.trancher_identite_personne(text, text, uuid, text, boolean, text, uuid),
  public.trancher_identite_entite(text, text, text, text, boolean, text, uuid)
  TO authenticated, service_role;
