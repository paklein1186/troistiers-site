-- Perméabilité Pilote ↔ base ↔ ChangeTheGame, étape 1 : la base (décision de PA du 4/12/2026 ;
-- fiche https://claude.ai/artifact/QeYwiZKRp7Btcaacvabwr6, « Mise à jour du 4/12 »). Prolonge le palier 1 projets ↔ quêtes.
-- La base reste maîtresse des projets, de leur registre et des tâches. Rien n'est envoyé à ChangeTheGame ici (étape 2).
--
-- 1. Classes de quêtes : table classes_quete et correspondances (copie de communaute.yaml › quetes ; un test du site
--    vérifie que les deux disent la même chose) ; projets.classe (réglée à la main) et classe_projet() (déduite sinon).
-- 2. Tâches : visibilite interne | ouverte (ouverte_contribution reste, tenue en accord par un déclencheur).
-- 3. Registre des personnes d'un projet : suivi (N2), contributeur (N3), équipe (N4), lead.
-- 4. Entités liées au projet et leur rôle : lieu concerné, partenaire, financeur, commanditaire.
-- 5. Heures déclarées sur une tâche (site, ChangeTheGame, Pilote ; provenance gardée).
-- Retour en arrière : supabase/rollbacks/20261204100000_permeabilite_a1_base.sql

-- ---------------------------------------------------------------------------
-- 1. Classes de quêtes
-- ---------------------------------------------------------------------------
CREATE TABLE public.classes_quete (
  code text PRIMARY KEY CHECK (code ~ '^[a-z][a-z0-9_]{0,39}$' AND code <> 'aucune'),
  libelle text NOT NULL,
  sensibilite text NOT NULL CHECK (sensibilite IN ('transparent', 'semi_sensible', 'sensible')),
  visibilite_ctg text NOT NULL CHECK (visibilite_ctg IN ('publique', 'membres', 'equipe')),
  quete_longue boolean NOT NULL DEFAULT false,
  ordre int NOT NULL DEFAULT 0
);
-- Classe d'un projet sans classe réglée : famille du Pilote, chantier, nature. classe NULL = « aucune » (pas une quête).
CREATE TABLE public.classes_correspondances (
  type text NOT NULL CHECK (type IN ('famille', 'chantier', 'nature')),
  ref text NOT NULL,
  classe text REFERENCES public.classes_quete(code) ON DELETE CASCADE,
  PRIMARY KEY (type, ref)
);
ALTER TABLE public.classes_quete ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.classes_correspondances ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Classes lisibles" ON public.classes_quete FOR SELECT TO authenticated USING (true);

INSERT INTO public.classes_quete (code, libelle, sensibilite, visibilite_ctg, quete_longue, ordre) VALUES
  ('mission',        'Missions en cours',     'semi_sensible', 'membres',  false, 1),
  ('structurant',    'Projet structurant',    'semi_sensible', 'membres',  false, 2),
  ('groupe_travail', 'Groupe de travail',     'transparent',   'publique', true,  3),
  ('socle',          'Opérationnel du socle', 'sensible',      'equipe',   false, 4);
INSERT INTO public.classes_correspondances (type, ref, classe) VALUES
  ('famille', 'coordination-spw', 'mission'),
  ('famille', 'socle-strategie', 'socle'), ('famille', 'socle-admin', 'socle'), ('famille', 'socle-finances', 'socle'),
  ('famille', 'socle-animation', 'socle'), ('famille', 'socle-instruments', 'structurant'),
  ('famille', 'gt-sdc', 'groupe_travail'), ('famille', 'gt-amo', 'groupe_travail'), ('famille', 'gt-europe', 'groupe_travail'),
  ('famille', 'gt-maison-retraite', 'groupe_travail'), ('famille', 'gt-territoires', 'groupe_travail'),
  ('famille', 'gt-recherche', 'groupe_travail'), ('famille', 'gt-pistes', NULL),
  ('chantier', 'SPW', 'mission'), ('chantier', 'EPLUS', 'structurant'), ('chantier', 'INSTR', 'structurant'),
  ('chantier', 'FIN', 'socle'), ('chantier', 'FONDS', 'structurant'), ('chantier', 'GOUV', 'socle'), ('chantier', 'COM', 'socle'), ('chantier', 'PROJ', NULL),
  ('nature', 'mission', 'mission'), ('nature', 'projet', 'structurant'), ('nature', 'groupe_travail', 'groupe_travail'),
  ('nature', 'opportunite', NULL), ('nature', 'idee', NULL);

-- Décision C du 4/12 : le chantier FIN du Pilote se partage en deux. FIN = finances internes (comptabilité, budget,
-- facturation) → famille « Finances et facturation » ; FONDS = recherche de financements → « Financements et instruments ».
-- Tant que l'artefact n'a pas trié ses tâches, tout FIN reste au socle (réservé à l'équipe) : rien ne sort par erreur.
UPDATE public.pilote_classement SET famille = 'socle-finances' WHERE source = 'pilote-33' AND type = 'chantier' AND ref = 'FIN';
INSERT INTO public.pilote_classement (source, type, ref, famille) VALUES ('pilote-33', 'chantier', 'FONDS', 'socle-instruments')
  ON CONFLICT (source, type, ref) DO NOTHING;

-- Remplacer toutes les classes et correspondances depuis communaute.yaml (le serveur du site, ou une autre communauté).
-- p : { classes: { code: {libelle, sensibilite, visibilite_ctg, quete_longue, ordre} },
--       correspondances: { familles: {ref: classe|aucune}, chantiers: {…}, natures: {…} } }
CREATE FUNCTION public.regler_classes_quete(p jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  k text; v jsonb; t text; r text;
BEGIN
  IF jsonb_typeof(p -> 'classes') <> 'object' THEN
    RAISE EXCEPTION 'classes attendues' USING ERRCODE = 'check_violation';
  END IF;
  DELETE FROM classes_correspondances;
  -- Une classe qui disparaît : les projets qui la portaient retombent sur la correspondance.
  UPDATE projets SET classe = NULL WHERE classe IS NOT NULL AND NOT (p -> 'classes') ? classe;
  DELETE FROM classes_quete WHERE NOT (p -> 'classes') ? code;
  FOR k, v IN SELECT * FROM jsonb_each(p -> 'classes') LOOP
    INSERT INTO classes_quete (code, libelle, sensibilite, visibilite_ctg, quete_longue, ordre)
    VALUES (k, v ->> 'libelle', v ->> 'sensibilite', v ->> 'visibilite_ctg', COALESCE((v ->> 'quete_longue')::boolean, false),
            COALESCE((v ->> 'ordre')::int, 0))
    ON CONFLICT (code) DO UPDATE SET libelle = EXCLUDED.libelle, sensibilite = EXCLUDED.sensibilite,
      visibilite_ctg = EXCLUDED.visibilite_ctg, quete_longue = EXCLUDED.quete_longue, ordre = EXCLUDED.ordre;
  END LOOP;
  FOR t, v IN SELECT * FROM jsonb_each(COALESCE(p -> 'correspondances', '{}'::jsonb)) LOOP
    IF t NOT IN ('familles', 'chantiers', 'natures') THEN CONTINUE; END IF;
    FOR k, r IN SELECT key, value #>> '{}' FROM jsonb_each(v) LOOP
      INSERT INTO classes_correspondances (type, ref, classe)
      VALUES (rtrim(t, 's'), k, nullif(r, 'aucune'));
    END LOOP;
  END LOOP;
END;
$$;

ALTER TABLE public.projets ADD COLUMN classe text REFERENCES public.classes_quete(code) ON UPDATE CASCADE;
COMMENT ON COLUMN public.projets.classe IS 'Classe de quête réglée par la coordination ; NULL = déduite (classe_projet)';

-- Chantier d'un projet : celui des tâches du projet dans les couloirs du Pilote racine (le plus fréquent).
CREATE FUNCTION public.chantier_projet(pr public.projets)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c ->> 'code'
  FROM public.taches t
  JOIN public.projets r ON r.id = COALESCE(pr.parent_id, pr.id)
  CROSS JOIN LATERAL jsonb_array_elements(r.couloirs) c
  WHERE t.projet_id = pr.id AND NOT t.absence AND c ->> 'nom' = t.couloir AND c ? 'code'
  GROUP BY 1 ORDER BY count(*) DESC, 1 LIMIT 1;
$$;

-- Classe d'un projet : réglée, sinon famille du Pilote, chantier, nature. NULL = pas une quête (piste, idée).
-- Une correspondance « aucune » arrête la recherche : une piste reste une piste même si sa nature dirait autre chose.
CREATE FUNCTION public.classe_projet(pr public.projets)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_ref text;
  c public.classes_correspondances;
BEGIN
  IF pr.classe IS NOT NULL THEN RETURN pr.classe; END IF;
  IF pr.parent_id IS NOT NULL AND pr.source_pilote IS NOT NULL THEN
    v_ref := public.famille_mission(pr.source_pilote, pr);
    SELECT * INTO c FROM classes_correspondances WHERE type = 'famille' AND ref = v_ref;
    IF FOUND THEN RETURN c.classe; END IF;
  END IF;
  v_ref := public.chantier_projet(pr);
  SELECT * INTO c FROM classes_correspondances WHERE type = 'chantier' AND ref = v_ref;
  IF FOUND THEN RETURN c.classe; END IF;
  SELECT * INTO c FROM classes_correspondances WHERE type = 'nature' AND ref = pr.nature;
  IF FOUND THEN RETURN c.classe; END IF;
  RETURN NULL;
END;
$$;

-- Régler (ou rendre à la correspondance, p_classe NULL) la classe d'un projet : coordination.
-- Permis sur une copie synchronisée du Pilote (réglage propre au site, gardé aux synchronisations).
CREATE FUNCTION public.regler_classe(p_projet uuid, p_classe text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_avant text;
BEGIN
  IF public.niveau_reseau(v_acteur) < 5 THEN
    RAISE EXCEPTION 'réservé à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT classe INTO v_avant FROM projets WHERE id = p_projet;
  IF NOT FOUND THEN RAISE EXCEPTION 'projet inconnu' USING ERRCODE = 'no_data_found'; END IF;
  IF p_classe IS NOT NULL AND NOT EXISTS (SELECT 1 FROM classes_quete WHERE code = p_classe) THEN
    RAISE EXCEPTION 'classe inconnue : %', p_classe USING ERRCODE = 'check_violation';
  END IF;
  UPDATE projets SET classe = p_classe WHERE id = p_projet;
  PERFORM public.noter(v_acteur, 'humain', 'classe_projet', 'projet', p_projet::text,
                       jsonb_build_object('classe', v_avant), jsonb_build_object('classe', p_classe));
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Visibilité des tâches : interne (équipe, N4) | ouverte (membres qui ont accès à la quête, qui peuvent la prendre)
-- ---------------------------------------------------------------------------
ALTER TABLE public.taches ADD COLUMN visibilite text NOT NULL DEFAULT 'interne' CHECK (visibilite IN ('interne', 'ouverte'));
UPDATE public.taches SET visibilite = 'ouverte' WHERE ouverte_contribution;
-- ouverte_contribution (palier 1) et visibilite disent la même chose : qui change l'une change l'autre.
CREATE FUNCTION public.accorder_visibilite_tache()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.ouverte_contribution AND NEW.visibilite = 'interne' THEN NEW.visibilite := 'ouverte'; END IF;
  ELSIF NEW.visibilite IS DISTINCT FROM OLD.visibilite THEN
    NULL;
  ELSIF NEW.ouverte_contribution IS DISTINCT FROM OLD.ouverte_contribution THEN
    NEW.visibilite := CASE WHEN NEW.ouverte_contribution THEN 'ouverte' ELSE 'interne' END;
  END IF;
  NEW.ouverte_contribution := NEW.visibilite = 'ouverte';
  RETURN NEW;
END;
$$;
CREATE TRIGGER taches_visibilite BEFORE INSERT OR UPDATE ON public.taches
  FOR EACH ROW EXECUTE FUNCTION public.accorder_visibilite_tache();

CREATE FUNCTION public.regler_visibilite_tache(p_tache uuid, p_visibilite text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_visibilite NOT IN ('interne', 'ouverte') THEN
    RAISE EXCEPTION 'visibilité inconnue : %', p_visibilite USING ERRCODE = 'check_violation';
  END IF;
  -- Mêmes droits et même journal que l'ouverture aux contributions (palier 1).
  PERFORM public.ouvrir_contribution(p_tache, p_visibilite = 'ouverte', p_acteur);
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Registre des personnes d'un projet
-- ---------------------------------------------------------------------------
-- suivi (N2 : face filtrée, nouvelles), contributeur (N3), equipe (N4), lead (pilote le projet).
-- Les badges du projet (referent_mission, membre_equipe, lecteur_quete) comptent aussi : registre_projet() les réunit.
CREATE TABLE public.projet_registre (
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  personne_id uuid NOT NULL REFERENCES public.personnes(id) ON DELETE CASCADE,
  niveau text NOT NULL CHECK (niveau IN ('suivi', 'contributeur', 'equipe', 'lead')),
  provenance text NOT NULL DEFAULT 'site' CHECK (provenance IN ('site', 'ctg', 'pilote', 'automatique')),
  debut timestamptz NOT NULL DEFAULT now(),
  fin timestamptz,                         -- vide = tant que le projet dure ; la lecture continue 3 mois après la clôture
  maj_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (projet_id, personne_id)
);
CREATE INDEX projet_registre_personne ON public.projet_registre (personne_id);
ALTER TABLE public.projet_registre ENABLE ROW LEVEL SECURITY;   -- aucune politique : lecture et écriture par fonctions

CREATE FUNCTION public.rang_registre(n text) RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE n WHEN 'suivi' THEN 2 WHEN 'contributeur' THEN 3 WHEN 'equipe' THEN 4 WHEN 'lead' THEN 5 END $$;

-- Registre complet d'un projet : la table, plus les badges en cours sur le projet ; le niveau le plus haut l'emporte.
-- Accès en cours seulement (fin passée = sorti), sauf la lecture des anciens membres d'équipe (acces_anciens) : suivi.
CREATE FUNCTION public.registre_projet(p_projet uuid)
RETURNS TABLE (personne_id uuid, nom text, niveau text, provenance text, fin timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH tout AS (
    SELECT r.personne_id, r.niveau, r.provenance, r.fin FROM projet_registre r
    WHERE r.projet_id = p_projet AND (r.fin IS NULL OR r.fin > now())
    UNION ALL
    SELECT ba.personne_id,
           CASE ba.badge_code WHEN 'referent_mission' THEN 'lead' WHEN 'membre_equipe' THEN 'equipe'
                              WHEN 'lecteur_quete' THEN 'contributeur' END,
           CASE ba.source WHEN 'changethegame' THEN 'ctg' ELSE 'automatique' END, ba.fin
    FROM badge_attributions ba
    WHERE ba.portee_type = 'projet' AND ba.portee_id = p_projet AND ba.statut = 'actif'
      AND ba.badge_code IN ('referent_mission', 'membre_equipe', 'lecteur_quete')
      AND ba.debut <= now() AND (ba.fin IS NULL OR ba.fin > now())
    UNION ALL
    SELECT a.personne_id, 'suivi', 'automatique', a.jusqu_au FROM acces_anciens a
    WHERE a.projet_id = p_projet AND a.jusqu_au > now()
  )
  SELECT DISTINCT ON (t.personne_id) t.personne_id, COALESCE(p.nom, p.email), t.niveau, t.provenance, t.fin
  FROM tout t JOIN personnes p ON p.id = t.personne_id
  ORDER BY t.personne_id, public.rang_registre(t.niveau) DESC, t.fin DESC NULLS FIRST;
$$;

-- Inscrire, changer ou retirer (p_niveau NULL) une personne du registre.
-- Gestionnaires du projet ou coordination ; la personne elle-même peut s'inscrire en suivi ou se retirer.
-- p_provenance 'ctg' : réservé au serveur (retour depuis ChangeTheGame, étape 3).
CREATE FUNCTION public.regler_registre(p_projet uuid, p_personne uuid, p_niveau text, p_fin timestamptz DEFAULT NULL,
                                      p_provenance text DEFAULT 'site', p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_gere boolean;
  v_avant text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM projets WHERE id = p_projet) THEN
    RAISE EXCEPTION 'projet inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  IF p_niveau IS NOT NULL AND public.rang_registre(p_niveau) IS NULL THEN
    RAISE EXCEPTION 'niveau inconnu : %', p_niveau USING ERRCODE = 'check_violation';
  END IF;
  IF p_provenance NOT IN ('site', 'ctg', 'pilote', 'automatique') THEN
    RAISE EXCEPTION 'provenance inconnue' USING ERRCODE = 'check_violation';
  END IF;
  IF p_provenance <> 'site' AND NOT (auth.uid() IS NULL AND public.appel_serveur()) THEN
    RAISE EXCEPTION 'provenance réservée au serveur' USING ERRCODE = 'insufficient_privilege';
  END IF;
  v_gere := public.niveau_reseau(v_acteur) >= 5 OR public.a_droit(v_acteur, p_projet, 'gerer');
  SELECT niveau INTO v_avant FROM projet_registre WHERE projet_id = p_projet AND personne_id = p_personne;
  -- Soi-même : s'inscrire en suivi, ou se retirer (quel que soit son niveau).
  IF NOT v_gere AND NOT (p_personne = v_acteur AND (p_niveau IS NULL
                         OR (p_niveau = 'suivi' AND COALESCE(v_avant, 'suivi') = 'suivi'))) THEN
    RAISE EXCEPTION 'réservé à l''équipe du projet' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF p_niveau IS NULL THEN
    DELETE FROM projet_registre WHERE projet_id = p_projet AND personne_id = p_personne;
  ELSE
    INSERT INTO projet_registre (projet_id, personne_id, niveau, provenance, fin)
    VALUES (p_projet, p_personne, p_niveau, p_provenance, p_fin)
    ON CONFLICT (projet_id, personne_id) DO UPDATE
      SET niveau = EXCLUDED.niveau, provenance = EXCLUDED.provenance, fin = EXCLUDED.fin, maj_le = now();
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'registre_projet', 'projet', p_projet::text,
                       jsonb_build_object('personne', p_personne, 'niveau', v_avant),
                       jsonb_build_object('personne', p_personne, 'niveau', p_niveau, 'provenance', p_provenance));
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Entités liées au projet
-- ---------------------------------------------------------------------------
-- Même repérage que les badges d'appartenance (appartenances) : fiche ChangeTheGame GUILD ou COMPANY ;
-- AUTRE = une entité qui n'a pas (encore) de fiche sur ChangeTheGame, nommée seulement.
CREATE TABLE public.projet_entites (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  entite_ctg text NOT NULL CHECK (entite_ctg IN ('GUILD', 'COMPANY', 'AUTRE')),
  entite_id text CHECK (entite_id ~ '^[A-Za-z0-9_-]{1,64}$'),
  entite_nom text NOT NULL CHECK (length(entite_nom) BETWEEN 1 AND 120),
  role text NOT NULL CHECK (role IN ('lieu_concerne', 'partenaire', 'financeur', 'commanditaire')),
  provenance text NOT NULL DEFAULT 'site' CHECK (provenance IN ('site', 'ctg', 'pilote')),
  cree_le timestamptz NOT NULL DEFAULT now(),
  CHECK ((entite_ctg = 'AUTRE') = (entite_id IS NULL))
);
CREATE UNIQUE INDEX projet_entites_unique ON public.projet_entites
  (projet_id, entite_ctg, COALESCE(entite_id, lower(entite_nom)), role);
ALTER TABLE public.projet_entites ENABLE ROW LEVEL SECURITY;

-- Lier (ou délier, p_retirer) une entité : gestionnaires du projet ou coordination.
CREATE FUNCTION public.lier_entite(p_projet uuid, p_ctg text, p_id text, p_nom text, p_role text,
                                   p_retirer boolean DEFAULT false, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
BEGIN
  IF NOT (public.niveau_reseau(v_acteur) >= 5 OR public.a_droit(v_acteur, p_projet, 'gerer')) THEN
    RAISE EXCEPTION 'réservé à l''équipe du projet' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF p_retirer THEN
    DELETE FROM projet_entites WHERE projet_id = p_projet AND entite_ctg = p_ctg AND role = p_role
      AND COALESCE(entite_id, lower(entite_nom)) = COALESCE(nullif(p_id, ''), lower(trim(p_nom)));
  ELSE
    INSERT INTO projet_entites (projet_id, entite_ctg, entite_id, entite_nom, role)
    VALUES (p_projet, p_ctg, nullif(p_id, ''), trim(p_nom), p_role)
    ON CONFLICT (projet_id, entite_ctg, COALESCE(entite_id, lower(entite_nom)), role) DO UPDATE SET entite_nom = EXCLUDED.entite_nom;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', CASE WHEN p_retirer THEN 'entite_deliee' ELSE 'entite_liee' END, 'projet',
                       p_projet::text, NULL, jsonb_build_object('ctg', p_ctg, 'id', p_id, 'nom', p_nom, 'role', p_role));
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Heures déclarées sur une tâche
-- ---------------------------------------------------------------------------
CREATE TABLE public.heures_taches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tache_id uuid NOT NULL REFERENCES public.taches(id) ON DELETE CASCADE,
  personne_id uuid REFERENCES public.personnes(id) ON DELETE SET NULL,
  heures numeric(6,2) NOT NULL CHECK (heures > 0 AND heures <= 200),
  jour date NOT NULL DEFAULT current_date,
  note text CHECK (length(note) <= 500),
  provenance text NOT NULL DEFAULT 'site' CHECK (provenance IN ('site', 'ctg', 'pilote')),
  ref_externe text,                         -- identifiant chez ChangeTheGame : une déclaration n'arrive qu'une fois
  cree_le timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provenance, ref_externe)
);
CREATE INDEX heures_taches_tache ON public.heures_taches (tache_id);
ALTER TABLE public.heures_taches ENABLE ROW LEVEL SECURITY;

-- Déclarer des heures : la personne elle-même si elle est contributrice ou plus sur le projet, ou responsable de la
-- tâche ; un gestionnaire pour quelqu'un d'autre. Depuis ChangeTheGame (p_provenance 'ctg') : serveur seulement.
CREATE FUNCTION public.declarer_heures(p_tache uuid, p_heures numeric, p_jour date DEFAULT NULL, p_note text DEFAULT NULL,
                                       p_personne uuid DEFAULT NULL, p_provenance text DEFAULT 'site',
                                       p_ref_externe text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_personne uuid := COALESCE(p_personne, v_acteur);
  t public.taches;
  v_id uuid;
  v_serveur boolean := auth.uid() IS NULL AND public.appel_serveur();
BEGIN
  SELECT * INTO t FROM taches WHERE id = p_tache;
  IF NOT FOUND THEN RAISE EXCEPTION 'tâche inconnue' USING ERRCODE = 'no_data_found'; END IF;
  IF p_provenance NOT IN ('site', 'ctg', 'pilote') OR (p_provenance <> 'site' AND NOT v_serveur) THEN
    RAISE EXCEPTION 'provenance réservée au serveur' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF NOT v_serveur OR p_provenance = 'site' THEN
    IF NOT (public.niveau_reseau(v_acteur) >= 5 OR public.a_droit(v_acteur, t.projet_id, 'gerer')
            OR (v_personne = v_acteur AND (v_acteur IS NOT DISTINCT FROM t.responsable OR v_acteur = ANY (t.responsables)
                OR EXISTS (SELECT 1 FROM public.registre_projet(t.projet_id) r
                           WHERE r.personne_id = v_acteur AND public.rang_registre(r.niveau) >= 3)))) THEN
      RAISE EXCEPTION 'réservé aux personnes qui travaillent sur le projet' USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;
  INSERT INTO heures_taches (tache_id, personne_id, heures, jour, note, provenance, ref_externe)
  VALUES (p_tache, v_personne, p_heures, COALESCE(p_jour, current_date), nullif(trim(p_note), ''), p_provenance,
          nullif(p_ref_externe, ''))
  ON CONFLICT (provenance, ref_externe) DO UPDATE SET heures = EXCLUDED.heures, jour = EXCLUDED.jour, note = EXCLUDED.note
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- Heures d'une tâche et d'un projet (somme, nombre de personnes) : pour la fiche et le suivi des contributions.
CREATE FUNCTION public.heures_projet(p_projet uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'total', COALESCE(sum(h.heures), 0),
    'personnes', count(DISTINCT h.personne_id),
    'par_provenance', COALESCE((SELECT jsonb_object_agg(provenance, s) FROM (
        SELECT h2.provenance, sum(h2.heures) s FROM heures_taches h2 JOIN taches t2 ON t2.id = h2.tache_id
        WHERE t2.projet_id = p_projet GROUP BY 1) x), '{}'::jsonb))
  FROM heures_taches h JOIN taches t ON t.id = h.tache_id WHERE t.projet_id = p_projet;
$$;

-- ---------------------------------------------------------------------------
-- Droits
-- ---------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.regler_classes_quete(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.regler_classes_quete(jsonb) TO service_role;
REVOKE ALL ON FUNCTION public.chantier_projet(public.projets) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.classe_projet(public.projets) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.classe_projet(public.projets) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.registre_projet(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.registre_projet(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.heures_projet(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.heures_projet(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.regler_classe(uuid, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.regler_visibilite_tache(uuid, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.regler_registre(uuid, uuid, text, timestamptz, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.lier_entite(uuid, text, text, text, text, boolean, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.declarer_heures(uuid, numeric, date, text, uuid, text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.regler_classe(uuid, text, uuid), public.regler_visibilite_tache(uuid, text, uuid),
  public.regler_registre(uuid, uuid, text, timestamptz, text, uuid), public.lier_entite(uuid, text, text, text, text, boolean, uuid),
  public.declarer_heures(uuid, numeric, date, text, uuid, text, text, uuid) TO authenticated, service_role;
