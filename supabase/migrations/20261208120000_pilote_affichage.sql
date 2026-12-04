-- Pilote 3/3 : rattrapage de l'affichage de la copie du site sur l'artefact (refonte du 1/12/2026), option A de PA.
--
-- La copie reste en lecture seule (gel du 27/11, option D) : rien de ce qui suit n'ajoute de geste d'écriture.
-- On garde simplement, à chaque synchronisation, des champs de l'export 1.1 que le site ignorait jusqu'ici :
-- 1. hebdo_points : les points inscrits pour la réunion hebdomadaire (vue « Hebdo », en lecture) ;
-- 2. tasks[].notes_liste et tasks[].maj_par : notes datées une par ligne, « modifiée par » sur la fiche ;
-- 3. absences[].source : l'étiquette « grille » des congés venus de la grille des prestations ;
-- 4. propositions : keep_id / drop_id (vue de fusion), tâche proposée (création), texte (décision), motif de rejet,
--    date et tâche résultante ; journal : date d'annulation.
-- Aucun changement de version du contrat : ces champs sont déjà dans l'export 1.1.
-- Rangé à part (pilote_complements), relu seulement par affichage_pilote(), avec le même droit que tableau_pilote()
-- (niveau 4 sur le Pilote, puis sur chaque mission). historique_pilote() renvoie aussi les détails gardés.
-- Retour en arrière : supabase/rollbacks/20261208120000_pilote_affichage.sql.

CREATE TABLE public.pilote_complements (
  source text NOT NULL,
  type text NOT NULL CHECK (type IN ('tache', 'absence', 'hebdo')),
  ref text NOT NULL,
  projet_id uuid REFERENCES public.projets(id) ON DELETE CASCADE,
  donnees jsonb NOT NULL DEFAULT '{}'::jsonb,
  importe_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (source, type, ref)
);
ALTER TABLE public.pilote_complements ENABLE ROW LEVEL SECURITY;
-- Aucune politique : la table ne se lit que par affichage_pilote().

-- Recopie des compléments d'affichage (appelée par importer_pilote_missions, après le noyau). L'export est la liste
-- complète : les compléments du Pilote sont remplacés à chaque synchronisation.
CREATE FUNCTION public.importer_pilote_complements(p_source text, p_export jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_racine uuid;
  v_famille uuid[];
  n_hebdo int := 0;
  n_taches int := 0;
  n_abs int := 0;
BEGIN
  SELECT id INTO v_racine FROM public.projets WHERE ref_externe = p_source;
  IF v_racine IS NULL THEN RETURN '{}'::jsonb; END IF;
  SELECT array_agg(id) INTO v_famille FROM public.projets WHERE id = v_racine OR parent_id = v_racine;
  DELETE FROM public.pilote_complements WHERE source = p_source;

  -- Tâches : notes datées (une par ligne) et auteur de la dernière modification.
  INSERT INTO public.pilote_complements (source, type, ref, projet_id, donnees)
  SELECT DISTINCT ON (x ->> 'id') p_source, 'tache', x ->> 'id', t.projet_id, dd.d
  FROM jsonb_array_elements(COALESCE(p_export -> 'tasks', '[]')) x
  JOIN public.taches t ON t.ref_externe = x ->> 'id' AND t.projet_id = ANY (v_famille) AND NOT t.absence,
  LATERAL (SELECT jsonb_strip_nulls(jsonb_build_object(
    'maj_par', left(x ->> 'maj_par', 100),
    'notes_liste', CASE WHEN jsonb_typeof(x -> 'notes_liste') = 'array' THEN (
      SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', left(n ->> 'id', 100), 'texte', left(n ->> 'texte', 2000),
                                                            'maj_le', left(n ->> 'maj_le', 40))) ORDER BY o)
      FROM jsonb_array_elements(x -> 'notes_liste') WITH ORDINALITY y(n, o)
      WHERE jsonb_typeof(n) = 'object' AND COALESCE(n ->> 'texte', '') <> '' AND o <= 300) END)) AS d) dd
  WHERE jsonb_typeof(x) = 'object' AND (x ->> 'supprime')::boolean IS NOT TRUE AND dd.d <> '{}'::jsonb;
  GET DIAGNOSTICS n_taches = ROW_COUNT;

  -- Absences : d'où elles viennent (« grille » = grille des prestations) et qui les a écrites.
  INSERT INTO public.pilote_complements (source, type, ref, projet_id, donnees)
  SELECT DISTINCT ON (x ->> 'id') p_source, 'absence', x ->> 'id', v_racine,
         jsonb_strip_nulls(jsonb_build_object('origine', left(x ->> 'source', 40), 'maj_par', left(x ->> 'maj_par', 100)))
  FROM jsonb_array_elements(COALESCE(p_export -> 'absences', '[]')) x
  WHERE jsonb_typeof(x) = 'object' AND COALESCE(x ->> 'id', '') <> '' AND (x ->> 'supprime')::boolean IS NOT TRUE
    AND (x ->> 'source' IS NOT NULL OR x ->> 'maj_par' IS NOT NULL);
  GET DIAGNOSTICS n_abs = ROW_COUNT;

  -- Points pour l'hebdo : rangés dans leur mission (même droit de lecture qu'elle), sinon dans le Pilote.
  INSERT INTO public.pilote_complements (source, type, ref, projet_id, donnees)
  SELECT DISTINCT ON (x ->> 'id') p_source, 'hebdo', x ->> 'id',
         COALESCE((SELECT p.id FROM public.projets p WHERE p.ref_externe = p_source || ':mission:' || (x ->> 'mission')), v_racine),
         jsonb_strip_nulls(jsonb_build_object(
           'kind', CASE WHEN x ->> 'kind' = 'deep' THEN 'deep' ELSE 'news' END,
           'titre', left(x ->> 'title', 300), 'detail', left(x ->> 'detail', 2000), 'theme', left(x ->> 'theme', 200),
           'tache', left(x ->> 'task_id', 60), 'mission', left(x ->> 'mission', 100), 'qui', left(x ->> 'who', 100),
           'statut', left(COALESCE(x ->> 'status', 'open'), 20), 'reunion', left(x ->> 'meeting', 10),
           'odj', CASE WHEN jsonb_typeof(x -> 'odj') = 'object' THEN left(x -> 'odj' ->> 'date', 10) END,
           'remis_depuis', left(x ->> 'reported_from', 10), 'cree_le', left(x ->> 'created_at', 40),
           'maj_le', left(x ->> 'maj_le', 40), 'maj_par', left(x ->> 'maj_par', 100)))
  FROM jsonb_array_elements(COALESCE(p_export -> 'hebdo_points', '[]')) x
  WHERE jsonb_typeof(x) = 'object' AND COALESCE(x ->> 'id', '') <> '' AND COALESCE(x ->> 'title', '') <> ''
    AND (x ->> 'supprime')::boolean IS NOT TRUE;
  GET DIAGNOSTICS n_hebdo = ROW_COUNT;

  -- Propositions : ce qu'il faut pour les montrer comme dans l'artefact (fusion, création, décision, issue).
  UPDATE public.pilote_historique h SET details = COALESCE(h.details, '{}'::jsonb) || jsonb_strip_nulls(jsonb_build_object(
      'garder', left(x ->> 'keep_id', 60), 'retirer', left(x ->> 'drop_id', 60), 'texte', left(x ->> 'text', 2000),
      'tache_proposee', CASE WHEN jsonb_typeof(x -> 'task') = 'object' AND length((x -> 'task')::text) <= 20000 THEN x -> 'task' END,
      'motif_rejet', left(x ->> 'reason_reject', 1000), 'decide_le', left(x ->> 'decided_at', 40),
      'tache_resultat', left(x ->> 'result_task', 60)))
  FROM jsonb_array_elements(COALESCE(p_export -> 'proposals', '[]')) x
  WHERE h.source = p_source AND h.ref = 'p:' || (x ->> 'id') AND jsonb_typeof(x) = 'object';
  -- Journal : une entrée annulée dans l'artefact le reste ici.
  UPDATE public.pilote_historique h SET details = COALESCE(h.details, '{}'::jsonb) || jsonb_build_object('annule_le', left(x ->> 'undone_at', 40))
  FROM jsonb_array_elements(COALESCE(p_export -> 'journal', '[]')) x
  WHERE h.source = p_source AND h.ref = 'j:' || (x ->> 'id') AND jsonb_typeof(x) = 'object' AND x ->> 'undone_at' IS NOT NULL;

  RETURN jsonb_build_object('points_hebdo', n_hebdo, 'taches', n_taches, 'absences', n_abs);
END;
$$;

-- Lecture des compléments : même droit que tableau_pilote (niveau 4 sur le Pilote), puis niveau 4 sur la mission.
CREATE FUNCTION public.affichage_pilote(p_source text, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  r public.projets;
BEGIN
  SELECT * INTO r FROM public.projets WHERE ref_externe = p_source;
  IF NOT FOUND OR public.niveau_projet(v_acteur, r.id) < 4 THEN
    RETURN NULL;
  END IF;
  RETURN jsonb_build_object(
    'hebdo', COALESCE((SELECT jsonb_agg(c.donnees || jsonb_build_object('id', c.ref) ORDER BY c.donnees ->> 'cree_le', c.ref)
                       FROM public.pilote_complements c
                       WHERE c.source = p_source AND c.type = 'hebdo' AND public.niveau_projet(v_acteur, c.projet_id) >= 4), '[]'::jsonb),
    'taches', COALESCE((SELECT jsonb_object_agg(c.ref, c.donnees) FROM public.pilote_complements c
                        WHERE c.source = p_source AND c.type = 'tache' AND public.niveau_projet(v_acteur, c.projet_id) >= 4), '{}'::jsonb),
    'absences', COALESCE((SELECT jsonb_object_agg(c.ref, c.donnees) FROM public.pilote_complements c
                          WHERE c.source = p_source AND c.type = 'absence' AND public.niveau_projet(v_acteur, c.projet_id) >= 4), '{}'::jsonb));
END;
$$;

-- Historique : renvoie aussi les détails gardés (avant / après, extrait, confiance, modification, fusion…).
CREATE OR REPLACE FUNCTION public.historique_pilote(p_projet uuid, p_acteur uuid DEFAULT NULL, p_limite int DEFAULT 300)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  pr public.projets;
BEGIN
  SELECT * INTO pr FROM public.projets WHERE id = p_projet;
  IF NOT FOUND OR public.niveau_projet(v_acteur, p_projet) < 4 THEN
    RETURN '[]'::jsonb;
  END IF;
  RETURN COALESCE((SELECT jsonb_agg(x ORDER BY x->>'quand' DESC) FROM (
    SELECT jsonb_build_object('ref', h.ref, 'quand', h.quand, 'genre', h.genre, 'type', h.type, 'qui', h.qui, 'resume', h.resume,
                              'tache', h.tache_ref, 'statut', h.statut, 'projet', p.titre, 'projet_id', p.id,
                              'source', h.details -> 'source', 'details', COALESCE(h.details, '{}'::jsonb) - 'source') AS x
    FROM public.pilote_historique h JOIN public.projets p ON p.id = h.projet_id
    WHERE (h.projet_id = p_projet OR (pr.parent_id IS NULL AND p.parent_id = p_projet))
      AND public.niveau_projet(v_acteur, h.projet_id) >= 4
    ORDER BY h.quand DESC NULLS LAST LIMIT greatest(1, least(p_limite, 1000))) s), '[]'::jsonb);
END;
$$;

-- Import : définition de 20261127190000_pilote_contrat_v1_1.sql, avec l'appel à importer_pilote_complements
-- (avant le contrat et en 1.x) et le nombre de points pour l'hebdo dans le bilan.
CREATE OR REPLACE FUNCTION public.importer_pilote_missions(p_source text, p_export jsonb, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_version text := p_export ->> 'schema_version';
  v_champs jsonb := public.pilote_champs_v1();
  v_ignores text[];
  v_manques text[];
  v_export jsonb;
  v_sup_taches text[];
  v_sup_missions text[];
  v_sup_abs text[];
  v_existantes text[];
  v_famille uuid[];
  v_racine uuid;
  v_compl jsonb;
  r jsonb;
  n_sup_t int := 0;
  n_sup_m int := 0;
  c text;
BEGIN
  IF public.niveau_reseau(v_acteur) < 5 AND NOT (auth.uid() IS NULL AND p_acteur IS NULL AND public.appel_serveur()) THEN
    RAISE EXCEPTION 'réservé à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;

  -- Export sans version : l'artefact d'avant le contrat. Importé comme avant, le temps qu'il passe en v1.
  IF v_version IS NULL THEN
    r := public.importer_pilote_missions_noyau(p_source, p_export, p_acteur);
    v_compl := public.importer_pilote_complements(p_source, p_export);
    PERFORM public.noter(v_acteur, 'systeme', 'import_pilote', 'pilote', p_source, NULL,
                         jsonb_build_object('version', '0', 'avertissement', 'export sans schema_version'));
    RETURN r || jsonb_build_object('version', '0', 'retours', public.verifier_retours_pilote(p_source, p_export),
      'points_hebdo', COALESCE((v_compl ->> 'points_hebdo')::int, 0),
      'avertissements', jsonb_build_array('Export sans « schema_version » : format d''avant le contrat v1, accepté pendant la transition.'));
  END IF;

  IF v_version !~ '^[0-9]+\.[0-9]+$' THEN
    RAISE EXCEPTION 'schema_version illisible : « % » (attendu « 1.0 », « 1.1 »…)', left(v_version, 20) USING ERRCODE = 'check_violation';
  END IF;
  IF split_part(v_version, '.', 1) <> '1' THEN
    RAISE EXCEPTION 'version % du contrat du Pilote non prise en charge (le site lit les versions 1.x) : rien n''a été importé', v_version
      USING ERRCODE = 'check_violation';
  END IF;
  IF jsonb_typeof(p_export -> 'tasks') IS DISTINCT FROM 'array' OR jsonb_typeof(p_export -> 'missions') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'export du Pilote attendu (tasks, missions)' USING ERRCODE = 'check_violation';
  END IF;

  -- Champs obligatoires de la v1 sur les objets suivis : id, maj_le, provenance (valeurs connues).
  SELECT array_agg(DISTINCT format('%s[%s] : %s', coll, COALESCE(x ->> 'id', '?'), manque)) INTO v_manques
  FROM (VALUES ('tasks'), ('missions'), ('absences'), ('proposals')) cs(coll),
       LATERAL jsonb_array_elements(COALESCE(p_export -> coll, '[]')) x,
       LATERAL (VALUES
         (CASE WHEN COALESCE(x ->> 'id', '') = '' THEN 'id manquant' END),
         (CASE WHEN x ->> 'maj_le' IS NULL THEN 'maj_le manquant' END),
         (CASE WHEN COALESCE(x ->> 'provenance', '') NOT IN ('artefact', 'site', 'ctg', 'agent') THEN 'provenance manquante ou inconnue' END)
       ) m(manque)
  WHERE manque IS NOT NULL;
  -- Contrat 1.1 et suivants : chaque sous-tâche porte son identifiant et sa date.
  IF split_part(v_version, '.', 2)::int >= 1 THEN
    SELECT array_cat(COALESCE(v_manques, '{}'), array_agg(DISTINCT format('tasks[%s].subtasks : id ou maj_le manquant', x ->> 'id')))
      INTO v_manques
    FROM jsonb_array_elements(p_export -> 'tasks') x, jsonb_array_elements(COALESCE(x -> 'subtasks', '[]')) s
    WHERE jsonb_typeof(s) = 'object' AND (COALESCE(s ->> 'id', '') = '' OR s ->> 'maj_le' IS NULL)
    HAVING count(*) > 0;
  END IF;
  IF v_manques IS NOT NULL THEN
    RAISE EXCEPTION 'export v% incomplet, rien n''a été importé : %', v_version,
      array_to_string(v_manques[1:5], ' ; ') || CASE WHEN cardinality(v_manques) > 5 THEN format(' (et %s autres)', cardinality(v_manques) - 5) ELSE '' END
      USING ERRCODE = 'check_violation';
  END IF;

  -- Champs inconnus (version mineure plus récente) : ignorés, et notés.
  SELECT array_agg(DISTINCT k ORDER BY k) INTO v_ignores FROM (
    SELECT 'racine.' || k AS k FROM jsonb_object_keys(p_export) k
    WHERE NOT (v_champs -> 'racine') ? k
    UNION
    SELECT coll || '.' || k FROM (VALUES ('tasks'), ('missions'), ('absences'), ('proposals'), ('journal')) cs(coll),
      LATERAL jsonb_array_elements(COALESCE(p_export -> coll, '[]')) x, LATERAL jsonb_object_keys(x) k
    WHERE jsonb_typeof(x) = 'object' AND NOT (v_champs -> coll) ? k) s;

  -- Suppressions signalées.
  SELECT COALESCE(array_agg(x ->> 'id'), '{}') INTO v_sup_taches FROM jsonb_array_elements(p_export -> 'tasks') x WHERE (x ->> 'supprime')::boolean IS TRUE;
  SELECT COALESCE(array_agg(x ->> 'id'), '{}') INTO v_sup_missions FROM jsonb_array_elements(p_export -> 'missions') x WHERE (x ->> 'supprime')::boolean IS TRUE;
  SELECT COALESCE(array_agg(x ->> 'id'), '{}') INTO v_sup_abs FROM jsonb_array_elements(COALESCE(p_export -> 'absences', '[]')) x WHERE (x ->> 'supprime')::boolean IS TRUE;
  v_export := p_export
    || jsonb_build_object('tasks', (SELECT COALESCE(jsonb_agg(x), '[]') FROM jsonb_array_elements(p_export -> 'tasks') x WHERE (x ->> 'supprime')::boolean IS NOT TRUE))
    || jsonb_build_object('missions', (SELECT COALESCE(jsonb_agg(x), '[]') FROM jsonb_array_elements(p_export -> 'missions') x WHERE (x ->> 'supprime')::boolean IS NOT TRUE))
    || jsonb_build_object('absences', (SELECT COALESCE(jsonb_agg(x), '[]') FROM jsonb_array_elements(COALESCE(p_export -> 'absences', '[]')) x WHERE (x ->> 'supprime')::boolean IS NOT TRUE));

  -- Tâches déjà connues (pour ne mettre « en proposition » que les nouvelles tâches d'agent).
  SELECT id INTO v_racine FROM public.projets WHERE ref_externe = p_source;
  SELECT COALESCE(array_agg(t.ref_externe), '{}') INTO v_existantes FROM public.taches t
  WHERE t.ref_externe IS NOT NULL AND t.projet_id IN (SELECT id FROM public.projets WHERE id = v_racine OR parent_id = v_racine);

  PERFORM set_config('tt.import_retrait', 'explicite', true);
  r := public.importer_pilote_missions_noyau(p_source, v_export, p_acteur);
  PERFORM set_config('tt.import_retrait', '', true);
  PERFORM set_config('tt.import', 'oui', true);
  v_racine := (r ->> 'racine')::uuid;
  SELECT array_agg(id) INTO v_famille FROM public.projets WHERE id = v_racine OR parent_id = v_racine;

  -- Provenance et date de dernière modification de chaque tâche, telles que l'artefact les déclare.
  UPDATE public.taches t SET
    provenance = CASE x ->> 'provenance' WHEN 'artefact' THEN 'pilote' ELSE x ->> 'provenance' END,
    maj_le = COALESCE((x ->> 'maj_le')::timestamptz, t.maj_le),
    en_proposition = CASE WHEN x ->> 'provenance' = 'agent' AND NOT (t.ref_externe = ANY (v_existantes)) THEN true ELSE t.en_proposition END
  FROM jsonb_array_elements(v_export -> 'tasks') x
  WHERE t.projet_id = ANY (v_famille) AND t.ref_externe = x ->> 'id';
  UPDATE public.projets p SET fiche = p.fiche || jsonb_build_object('maj_le', x ->> 'maj_le', 'provenance', x ->> 'provenance')
  FROM jsonb_array_elements(v_export -> 'missions') x
  WHERE p.ref_externe = p_source || ':mission:' || (x ->> 'id');

  -- Trace de chaque suppression signalée (contrat 1.1 : titre, auteur, motif, fusion), gardée pour l'équipe.
  INSERT INTO public.pilote_suppressions (source, type, ref, titre, motif, fusionnee_dans, maj_le, maj_par, projet_id)
  SELECT p_source, c.type, x ->> 'id', left(x ->> 'titre', 300), x ->> 'motif', x ->> 'fusionnee_dans',
         COALESCE((x ->> 'maj_le')::timestamptz, now()), x ->> 'maj_par',
         CASE c.type
           WHEN 'tache' THEN (SELECT t.projet_id FROM public.taches t WHERE t.projet_id = ANY (v_famille) AND t.ref_externe = x ->> 'id' LIMIT 1)
           WHEN 'mission' THEN (SELECT p.id FROM public.projets p WHERE p.ref_externe = p_source || ':mission:' || (x ->> 'id'))
           ELSE v_racine END
  FROM (VALUES ('tasks', 'tache'), ('missions', 'mission'), ('absences', 'absence')) c(coll, type),
       jsonb_array_elements(COALESCE(p_export -> c.coll, '[]')) x
  WHERE (x ->> 'supprime')::boolean IS TRUE AND COALESCE(x ->> 'id', '') <> ''
  ON CONFLICT (source, type, ref) DO UPDATE SET titre = COALESCE(EXCLUDED.titre, pilote_suppressions.titre),
    motif = EXCLUDED.motif, fusionnee_dans = EXCLUDED.fusionnee_dans, maj_le = EXCLUDED.maj_le, maj_par = EXCLUDED.maj_par,
    projet_id = COALESCE(EXCLUDED.projet_id, pilote_suppressions.projet_id);

  -- Suppressions : tâches et absences retirées ; une mission supprimée est close et marquée, jamais effacée.
  DELETE FROM public.taches WHERE projet_id = ANY (v_famille)
    AND (ref_externe = ANY (v_sup_taches) OR ref_externe = ANY (ARRAY(SELECT 'abs:' || a FROM unnest(v_sup_abs) a)));
  GET DIAGNOSTICS n_sup_t = ROW_COUNT;
  UPDATE public.projets SET etape = 'clos', fiche = fiche || jsonb_build_object('supprime_dans_artefact', now())
  WHERE ref_externe = ANY (ARRAY(SELECT p_source || ':mission:' || m FROM unnest(v_sup_missions) m));
  GET DIAGNOSTICS n_sup_m = ROW_COUNT;

  -- Compléments d'affichage (points pour l'hebdo, notes datées, origine des absences, détails des propositions).
  v_compl := public.importer_pilote_complements(p_source, v_export);

  PERFORM public.noter(v_acteur, 'systeme', 'import_pilote', 'pilote', p_source, NULL, jsonb_strip_nulls(jsonb_build_object(
    'version', v_version, 'champs_ignores', to_jsonb(v_ignores),
    'supprimes', jsonb_build_object('taches_et_absences', n_sup_t, 'missions_closes', n_sup_m))));
  RETURN (r - 'retirees') || jsonb_build_object('version', v_version, 'retirees', n_sup_t, 'missions_closes', n_sup_m,
    'retours', public.verifier_retours_pilote(p_source, p_export),
    'points_hebdo', COALESCE((v_compl ->> 'points_hebdo')::int, 0),
    'champs_ignores', COALESCE(to_jsonb(v_ignores), '[]'::jsonb));
END;
$$;

REVOKE ALL ON FUNCTION public.importer_pilote_complements(text, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.affichage_pilote(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.affichage_pilote(text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.historique_pilote(uuid, uuid, int) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.importer_pilote_missions(text, jsonb, uuid) TO authenticated, service_role;
