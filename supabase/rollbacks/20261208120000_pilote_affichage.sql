-- Retour en arrière de 20261208120000_pilote_affichage.sql (affichage de la copie du Pilote).
-- Remet importer_pilote_missions (20261127190000_pilote_contrat_v1_1.sql) et historique_pilote
-- (20261125120000_lot3_pilote_missions.sql) dans leur état d'avant, puis retire les compléments d'affichage
-- (points pour l'hebdo, notes datées, origine des absences). Les détails ajoutés aux propositions dans
-- pilote_historique restent en place (inoffensifs) ; la synchronisation suivante les réécrit tels quels.
BEGIN;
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
                              'source', h.details -> 'source') AS x
    FROM public.pilote_historique h JOIN public.projets p ON p.id = h.projet_id
    WHERE (h.projet_id = p_projet OR (pr.parent_id IS NULL AND p.parent_id = p_projet))
      AND public.niveau_projet(v_acteur, h.projet_id) >= 4
    ORDER BY h.quand DESC NULLS LAST LIMIT greatest(1, least(p_limite, 1000))) s), '[]'::jsonb);
END;
$$;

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
    PERFORM public.noter(v_acteur, 'systeme', 'import_pilote', 'pilote', p_source, NULL,
                         jsonb_build_object('version', '0', 'avertissement', 'export sans schema_version'));
    RETURN r || jsonb_build_object('version', '0', 'retours', public.verifier_retours_pilote(p_source, p_export),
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

  PERFORM public.noter(v_acteur, 'systeme', 'import_pilote', 'pilote', p_source, NULL, jsonb_strip_nulls(jsonb_build_object(
    'version', v_version, 'champs_ignores', to_jsonb(v_ignores),
    'supprimes', jsonb_build_object('taches_et_absences', n_sup_t, 'missions_closes', n_sup_m))));
  RETURN (r - 'retirees') || jsonb_build_object('version', v_version, 'retirees', n_sup_t, 'missions_closes', n_sup_m,
    'retours', public.verifier_retours_pilote(p_source, p_export),
    'champs_ignores', COALESCE(to_jsonb(v_ignores), '[]'::jsonb));
END;
$$;


DROP FUNCTION IF EXISTS public.affichage_pilote(text, uuid);
DROP FUNCTION IF EXISTS public.importer_pilote_complements(text, jsonb);
DROP TABLE IF EXISTS public.pilote_complements;
GRANT EXECUTE ON FUNCTION public.historique_pilote(uuid, uuid, int) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.importer_pilote_missions(text, jsonb, uuid) TO authenticated, service_role;
COMMIT;
