-- File « À valider » : ce que le Pilote détecte de nouveau dans un projet (décisions de PA du 8/12 : 1B, 2A, 3A).
-- Le Pilote capte, les humains décident. Après chaque import, la base compare ce que le Pilote dit d'un projet avec ce
-- qu'elle en avait vu la dernière fois (pilote_vus) et range les nouveautés éditoriales en propositions :
--   synthese : le contexte de la mission a changé → valider met à jour la synthèse du projet (texte corrigeable) ;
--   besoin   : une nouvelle ligne dans ses demandes → valider en fait un besoin du projet (non public) ;
--   personne : quelqu'un porte une tâche du projet sans être dans son équipe → valider l'ajoute comme partie prenante ;
--   entite   : un lieu, partenaire ou financeur nouvellement cité → valider le garde (la coordination le relie sur la fiche) ;
--   tache    : une nouvelle tâche → valider la retient (elle partira sur la quête, étape suivante).
-- Le mécanique (statut et échéance d'une tâche déjà connue) passe sans validation, comme avant (1B).
-- Qui valide : le référent et la coordination (2A). Chaque proposition peut être commentée, corrigée, écartée.
-- Une proposition remplacée par une plus récente (même objet) devient « périmée ». La copie du Pilote n'est pas touchée.

CREATE TABLE public.pilote_vus (
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  cle text NOT NULL,                 -- contexte | demande:<empreinte> | personne:<id> | tache:<ref> | entite:<cle>
  valeur text,
  vu_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (projet_id, cle)
);
ALTER TABLE public.pilote_vus ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.evolutions_projet (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('synthese', 'besoin', 'personne', 'entite', 'tache')),
  cle text NOT NULL,                 -- l'objet concerné (même forme que pilote_vus.cle)
  avant text,
  apres text NOT NULL,
  source text,                       -- d'où ça vient (source de la tâche, rôle du nom cité…)
  cible text,                        -- personne, tâche ou nom cité concerné
  statut text NOT NULL DEFAULT 'en_attente' CHECK (statut IN ('en_attente', 'validee', 'ecartee', 'perimee')),
  texte_final text,                  -- ce qui a été retenu (corrigé ou non)
  decide_par uuid REFERENCES public.personnes(id),
  decide_le timestamptz,
  cree_le timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX evolutions_projet_attente ON public.evolutions_projet (projet_id) WHERE statut = 'en_attente';
ALTER TABLE public.evolutions_projet ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.evolutions_commentaires (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  evolution_id uuid NOT NULL REFERENCES public.evolutions_projet(id) ON DELETE CASCADE,
  auteur uuid REFERENCES public.personnes(id),
  texte text NOT NULL CHECK (length(trim(texte)) BETWEEN 1 AND 2000),
  cree_le timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.evolutions_commentaires ENABLE ROW LEVEL SECURITY;

-- Ce que le Pilote dit aujourd'hui d'un projet, objet par objet.
CREATE FUNCTION public.etat_pilote_projet(p_projet uuid)
RETURNS TABLE (cle text, type text, valeur text, source text, cible text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT 'contexte', 'synthese', nullif(trim(p.fiche ->> 'contexte'), ''), NULL::text, NULL::text
  FROM public.projets p WHERE p.id = p_projet AND nullif(trim(p.fiche ->> 'contexte'), '') IS NOT NULL
  UNION ALL
  SELECT DISTINCT 'demande:' || md5(lower(l)), 'besoin', l, 'Demandes de la mission (Pilote)', NULL
  FROM public.projets p,
       LATERAL (SELECT left(trim(regexp_replace(x, '^\s*([-*•]|\d+[.)])\s*', '')), 200) AS l
                FROM regexp_split_to_table(COALESCE(p.fiche ->> 'demandes', ''), E'\n') x) s
  WHERE p.id = p_projet AND length(l) >= 3
  UNION ALL
  SELECT DISTINCT ON (r) 'personne:' || r, 'personne', COALESCE(pe.nom, 'Sans nom'), 'Porte la tâche « ' || t.titre || ' »', r::text
  FROM public.taches t, unnest(t.responsables) r, public.personnes pe
  WHERE t.projet_id = p_projet AND pe.id = r AND t.ref_externe IS NOT NULL
  UNION ALL
  SELECT 'tache:' || t.ref_externe, 'tache', t.titre,
         nullif(concat_ws(' · ', t.couloir, CASE WHEN t.echeance IS NOT NULL THEN 'échéance ' || to_char(t.echeance, 'DD/MM/YYYY') END), ''),
         t.id::text
  FROM public.taches t WHERE t.projet_id = p_projet AND t.ref_externe IS NOT NULL AND NOT COALESCE(t.absence, false)
  UNION ALL
  SELECT DISTINCT ON (a.cle) 'entite:' || a.cle, 'entite', a.libelle,
         CASE o ->> 'role' WHEN 'lieu_concerne' THEN 'Lieu concerné' WHEN 'lieu_titre' THEN 'Lieu nommé dans le titre'
              WHEN 'partenaire' THEN 'Partenaire' WHEN 'financeur' THEN 'Financeur' WHEN 'commanditaire' THEN 'Commanditaire'
              ELSE o ->> 'role' END, a.cle
  FROM public.alias_entites a, jsonb_array_elements(a.occurrences) o
  WHERE o ->> 'projet' = p_projet::text AND a.statut <> 'ecarte';
$$;

-- Après chaque import : nouveautés → propositions. Un projet vu pour la première fois est seulement mémorisé.
CREATE FUNCTION public.capter_evolutions_pilote()
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_projet uuid;
  v_n int := 0;
  e record;
  v_avant text;
  v_connu boolean;
BEGIN
  FOR v_projet IN
    SELECT p.id FROM public.projets p
    JOIN public.chantiers c ON c.projet_id = p.id AND c.statut = 'qualifie'
    WHERE p.source_pilote IS NOT NULL AND p.ref_externe IS NOT NULL
  LOOP
    v_connu := EXISTS (SELECT 1 FROM public.pilote_vus WHERE projet_id = v_projet);
    FOR e IN SELECT * FROM public.etat_pilote_projet(v_projet) LOOP
      SELECT valeur INTO v_avant FROM public.pilote_vus WHERE projet_id = v_projet AND cle = e.cle;
      IF NOT FOUND THEN
        INSERT INTO public.pilote_vus (projet_id, cle, valeur) VALUES (v_projet, e.cle, e.valeur);
        IF v_connu AND NOT (e.type = 'personne' AND EXISTS (
             SELECT 1 FROM public.chantier_membres m JOIN public.chantiers c ON c.id = m.chantier_id
             WHERE c.projet_id = v_projet AND m.personne_id::text = e.cible)) THEN
          INSERT INTO public.evolutions_projet (projet_id, type, cle, apres, source, cible)
          VALUES (v_projet, e.type, e.cle, e.valeur, e.source, e.cible);
          v_n := v_n + 1;
        END IF;
      ELSIF e.type = 'synthese' AND v_avant IS DISTINCT FROM e.valeur THEN
        -- Le contexte a encore changé : la proposition précédente est remplacée.
        UPDATE public.evolutions_projet SET statut = 'perimee'
        WHERE projet_id = v_projet AND cle = e.cle AND statut = 'en_attente';
        INSERT INTO public.evolutions_projet (projet_id, type, cle, avant, apres, source)
        VALUES (v_projet, 'synthese', e.cle,
                (SELECT synthese FROM public.chantiers WHERE projet_id = v_projet AND statut = 'qualifie' ORDER BY cree_le DESC LIMIT 1),
                e.valeur, 'Contexte de la mission (Pilote)');
        UPDATE public.pilote_vus SET valeur = e.valeur, vu_le = now() WHERE projet_id = v_projet AND cle = e.cle;
        v_n := v_n + 1;
      END IF;
    END LOOP;
    -- Une personne déjà dans l'équipe n'a rien à valider ; une tâche ou un nom disparu périme sa proposition.
    UPDATE public.evolutions_projet ev SET statut = 'perimee'
    WHERE ev.projet_id = v_projet AND ev.statut = 'en_attente' AND (
      (ev.type = 'personne' AND EXISTS (SELECT 1 FROM public.chantier_membres m JOIN public.chantiers c ON c.id = m.chantier_id
                                         WHERE c.projet_id = v_projet AND m.personne_id::text = ev.cible))
      OR (ev.type IN ('tache', 'entite', 'besoin') AND NOT EXISTS (SELECT 1 FROM public.etat_pilote_projet(v_projet) x WHERE x.cle = ev.cle)));
  END LOOP;
  RETURN v_n;
END;
$$;

CREATE FUNCTION public.peut_valider_evolutions(p_acteur uuid, p_projet uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p_acteur IS NOT NULL AND (public.niveau_reseau(p_acteur) >= 5
    OR COALESCE(public.rang_chantier(p_acteur, public.chantier_du_projet(p_projet)), 0) >= 3);
$$;

CREATE FUNCTION public.evolution_json(ev public.evolutions_projet)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object('id', ev.id, 'type', ev.type, 'avant', ev.avant, 'apres', ev.apres, 'source', ev.source,
    'cible', ev.cible, 'statut', ev.statut, 'texte_final', ev.texte_final, 'cree_le', ev.cree_le, 'decide_le', ev.decide_le,
    'decide_par', (SELECT nom FROM public.personnes WHERE id = ev.decide_par),
    'commentaires', COALESCE((SELECT jsonb_agg(jsonb_build_object('auteur', pe.nom, 'texte', k.texte, 'le', k.cree_le) ORDER BY k.cree_le)
                              FROM public.evolutions_commentaires k LEFT JOIN public.personnes pe ON pe.id = k.auteur
                              WHERE k.evolution_id = ev.id), '[]'::jsonb));
$$;

-- La file d'un projet : en attente, puis les 20 dernières décisions (référent et coordination).
CREATE FUNCTION public.evolutions_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN NOT public.peut_valider_evolutions(public.acteur(p_acteur), p_projet) THEN NULL ELSE jsonb_build_object(
    'en_attente', COALESCE((SELECT jsonb_agg(public.evolution_json(ev) ORDER BY ev.type, ev.cree_le)
                            FROM public.evolutions_projet ev WHERE ev.projet_id = p_projet AND ev.statut = 'en_attente'), '[]'::jsonb),
    'decidees', COALESCE((SELECT jsonb_agg(x ORDER BY x ->> 'decide_le' DESC) FROM (
                            SELECT public.evolution_json(ev) x FROM public.evolutions_projet ev
                            WHERE ev.projet_id = p_projet AND ev.statut IN ('validee', 'ecartee')
                            ORDER BY ev.decide_le DESC LIMIT 20) d), '[]'::jsonb)) END;
$$;

-- Valider (avec un texte corrigé éventuel) ou écarter.
CREATE FUNCTION public.decider_evolution(p_evolution uuid, p_decision text, p_texte text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  ev public.evolutions_projet;
  v_texte text;
  v_chantier uuid;
BEGIN
  SELECT * INTO ev FROM public.evolutions_projet WHERE id = p_evolution FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'proposition introuvable' USING ERRCODE = 'check_violation'; END IF;
  IF NOT public.peut_valider_evolutions(v_acteur, ev.projet_id) THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF ev.statut <> 'en_attente' THEN RAISE EXCEPTION 'proposition déjà traitée ou périmée' USING ERRCODE = 'check_violation'; END IF;
  IF p_decision NOT IN ('valider', 'ecarter') THEN RAISE EXCEPTION 'décision inconnue' USING ERRCODE = 'check_violation'; END IF;
  v_texte := COALESCE(nullif(trim(p_texte), ''), ev.apres);
  IF p_decision = 'valider' THEN
    v_chantier := public.chantier_du_projet(ev.projet_id);
    IF ev.type = 'synthese' THEN
      UPDATE public.chantiers SET synthese = left(v_texte, 8000), maj_le = now() WHERE id = v_chantier;
    ELSIF ev.type = 'besoin' THEN
      INSERT INTO public.besoins_projet (projet_id, titre, description, categorie, public, cree_par, maj_par)
      VALUES (ev.projet_id, left(v_texte, 200), 'Repéré par le Pilote dans les demandes de la mission.', 'GENERAL', false, v_acteur, v_acteur);
    ELSIF ev.type = 'personne' THEN
      INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_par)
      VALUES (v_chantier, ev.cible::uuid, 'partie_prenante', v_acteur) ON CONFLICT DO NOTHING;
    END IF;
  END IF;
  UPDATE public.evolutions_projet SET statut = CASE p_decision WHEN 'valider' THEN 'validee' ELSE 'ecartee' END,
         texte_final = CASE WHEN p_decision = 'valider' THEN v_texte END, decide_par = v_acteur, decide_le = now()
  WHERE id = p_evolution;
  PERFORM public.noter(v_acteur, 'humain', 'evolution_' || p_decision, 'projet', ev.projet_id::text, NULL,
                       jsonb_build_object('type', ev.type, 'apres', ev.apres, 'texte', v_texte));
  RETURN ev.type;
END;
$$;

CREATE FUNCTION public.commenter_evolution(p_evolution uuid, p_texte text, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_projet uuid;
  v_id uuid;
BEGIN
  SELECT projet_id INTO v_projet FROM public.evolutions_projet WHERE id = p_evolution;
  IF v_projet IS NULL OR NOT public.peut_valider_evolutions(v_acteur, v_projet) THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  INSERT INTO public.evolutions_commentaires (evolution_id, auteur, texte) VALUES (p_evolution, v_acteur, left(trim(p_texte), 2000))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- Accueil de l'espace membre : les projets où la personne a des propositions à valider (3A).
CREATE FUNCTION public.mes_evolutions_a_valider(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('projet', s.projet_id, 'titre', p.titre, 'n', s.n) ORDER BY s.n DESC), '[]'::jsonb)
  FROM (SELECT ev.projet_id, count(*) AS n FROM public.evolutions_projet ev
        JOIN public.chantiers c ON c.projet_id = ev.projet_id
        JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.role = 'referent' AND m.personne_id = public.acteur(p_acteur)
        WHERE ev.statut = 'en_attente' GROUP BY ev.projet_id) s
  JOIN public.projets p ON p.id = s.projet_id;
$$;

-- Coordination : toutes les propositions en attente (tableau de coordination).
CREATE FUNCTION public.nb_evolutions_a_valider(p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN public.niveau_reseau(public.acteur(p_acteur)) >= 5
    THEN (SELECT count(*)::int FROM public.evolutions_projet WHERE statut = 'en_attente') ELSE 0 END;
$$;
CREATE FUNCTION public.evolutions_a_valider(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN COALESCE((SELECT jsonb_agg(jsonb_build_object('projet', s.projet_id, 'titre', p.titre, 'n', s.n, 'types', s.types,
                                                       'referent', (SELECT pe.nom FROM public.chantiers c JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.role = 'referent'
                                                                    JOIN public.personnes pe ON pe.id = m.personne_id WHERE c.projet_id = s.projet_id LIMIT 1))
                                    ORDER BY s.n DESC)
    FROM (SELECT projet_id, count(*) AS n, jsonb_object_agg(type, nb) AS types
          FROM (SELECT projet_id, type, count(*) AS nb FROM public.evolutions_projet WHERE statut = 'en_attente' GROUP BY 1, 2) t
          GROUP BY projet_id) s
    JOIN public.projets p ON p.id = s.projet_id), '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.etat_pilote_projet(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.capter_evolutions_pilote() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.evolution_json(public.evolutions_projet) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.peut_valider_evolutions(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.capter_evolutions_pilote() TO service_role;
REVOKE ALL ON FUNCTION public.evolutions_projet(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decider_evolution(uuid, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.commenter_evolution(uuid, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mes_evolutions_a_valider(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.nb_evolutions_a_valider(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.evolutions_a_valider(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.evolutions_projet(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.decider_evolution(uuid, text, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.commenter_evolution(uuid, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.mes_evolutions_a_valider(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.nb_evolutions_a_valider(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.evolutions_a_valider(uuid) TO authenticated, service_role;
