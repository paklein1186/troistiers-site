-- Affichage de la copie du Pilote (rattrapage du 1/12) : points pour l'hebdo, notes datées, « modifiée par »,
-- origine des absences (grille), détails des propositions (fusion, création) ; lecture réservée à l'équipe.
-- Jeu : tests/fixtures/pilote-v1-1-exemple.json (données fictives), complété ci-dessous.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set export `cat tests/fixtures/pilote-v1-1-exemple.json`
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'autre@ex.org', 'Autre', 'partenaire_allie', NULL);
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
RESET ROLE;
CREATE TABLE public.t_export (e jsonb);
-- Compléments fictifs : un point d'hebdo rangé dans une mission et déjà placé à l'ODJ, une absence venue de la grille,
-- une proposition de fusion, une entrée de journal avec avant / après.
INSERT INTO public.t_export SELECT (:'export'::jsonb)
  || jsonb_build_object('hebdo_points', (:'export'::jsonb) -> 'hebdo_points' || '[{"id": "hp-test-grange", "kind": "news",
       "title": "Offre envoyée à la Grange", "detail": "Retour attendu fin du mois.", "theme": "Marché public SPW",
       "mission": "grange-essai", "who": "cam", "status": "odj", "meeting": "2026-11-30", "odj": {"date": "2026-11-30", "tabId": "t.x"},
       "created_at": "2026-11-27T09:00:00Z", "maj_le": "2026-11-30T08:43:00Z", "maj_par": "agent-hebdo", "provenance": "agent",
       "supprime": false}]'::jsonb)
  || jsonb_build_object('absences', (:'export'::jsonb) -> 'absences' || '[{"id": "abs-ben-grille", "who": "ben", "start": "2027-01-04",
       "end": "2027-01-08", "label": "Congé", "source": "grille", "maj_le": "2026-11-28T09:00:00Z", "maj_par": "agent-dispos",
       "provenance": "agent", "supprime": false}]'::jsonb)
  || jsonb_build_object('proposals', (:'export'::jsonb) -> 'proposals' || '[{"id": "p-test-fusion", "kind": "merge", "status": "pending",
       "keep_id": "GOUV-01", "drop_id": "GOUV-02", "patch": {"title": "Préparer l''AG"}, "reason": "Doublon probable.",
       "confidence": "haute", "author": "agent-coherence", "created_at": "2026-11-28T08:00:00Z", "maj_le": "2026-11-28T08:00:00Z",
       "maj_par": "agent-coherence", "provenance": "agent", "supprime": false}]'::jsonb)
  || jsonb_build_object('journal', (:'export'::jsonb) -> 'journal' || '[{"id": "j-test-ap", "ts": "2026-11-27T10:00:00Z", "who": "agent-pv",
       "type": "auto", "task_id": "GOUV-01", "summary": "Échéance repoussée", "before": {"end": "2027-02-28"}, "after": {"end": "2027-03-31"},
       "undone_at": "2026-11-27T11:00:00Z", "maj_le": "2026-11-27T11:00:00Z", "maj_par": "ana", "provenance": "artefact", "supprime": false}]'::jsonb);
GRANT SELECT ON public.t_export TO PUBLIC;

CREATE FUNCTION pg_temp.en(p_role text, p_uid text, p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  EXECUTE format('SET LOCAL ROLE %I', p_role);
  PERFORM set_config('test.uid', COALESCE(p_uid, ''), true);
  EXECUTE p_sql INTO r;
  RESET ROLE; PERFORM set_config('test.uid', '', true);
  RETURN COALESCE(nullif(r, ''), '∅');
EXCEPTION WHEN insufficient_privilege OR check_violation THEN
  RESET ROLE; PERFORM set_config('test.uid', '', true);
  RETURN 'refusé';
END $$;
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || got
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
CREATE TEMP TABLE bilan (b jsonb);
GRANT ALL ON bilan TO PUBLIC;

-- 1. Import 1.1 : rien d'ignoré, les points pour l'hebdo comptés dans le bilan.
SET ROLE service_role;
INSERT INTO bilan SELECT public.importer_pilote_missions('pilote-x', (SELECT e FROM t_export));
RESET ROLE;
SELECT pg_temp.ok('import : version, points pour l''hebdo, rien d''ignoré',
  (SELECT (b ->> 'version') || ' ' || (b ->> 'points_hebdo') || ' ' || (b ->> 'champs_ignores') FROM bilan), '1.1 2 []');

-- 2. La coordination lit les compléments d'affichage.
CREATE TEMP TABLE aff AS SELECT NULL::jsonb AS a;
GRANT ALL ON aff TO PUBLIC;
UPDATE aff SET a = pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.affichage_pilote('pilote-x')::text$q$)::jsonb;
SELECT pg_temp.ok('hebdo : deux points, dans l''ordre d''inscription',
  (SELECT string_agg(p ->> 'id' || ':' || (p ->> 'kind') || ':' || (p ->> 'statut'), ' ' ORDER BY o) FROM aff, jsonb_array_elements(a -> 'hebdo') WITH ORDINALITY y(p, o)),
  'hp-test-grange:news:odj hp-test-ag:deep:open');
SELECT pg_temp.ok('hebdo : ODJ, mission, thème et détail gardés',
  (SELECT p ->> 'odj' || ' ' || (p ->> 'mission') || ' ' || (p ->> 'theme') || ' / ' || (p ->> 'detail')
   FROM aff, jsonb_array_elements(a -> 'hebdo') p WHERE p ->> 'id' = 'hp-test-grange'),
  '2026-11-30 grange-essai Marché public SPW / Retour attendu fin du mois.');
SELECT pg_temp.ok('tâche : notes datées et « modifiée par »',
  (SELECT (a -> 'taches' -> 'GOUV-01' ->> 'maj_par') || ' ' || jsonb_array_length(a -> 'taches' -> 'GOUV-01' -> 'notes_liste')
     || ' ' || (a -> 'taches' -> 'GOUV-01' -> 'notes_liste' -> 0 ->> 'maj_le') FROM aff), 'ana 1 2026-11-20');
SELECT pg_temp.ok('tâche supprimée dans l''artefact : aucun complément', (SELECT (a -> 'taches' ? 'COM-05')::text FROM aff), 'false');
SELECT pg_temp.ok('absence : origine « grille »', (SELECT a -> 'absences' -> 'abs-ben-grille' ->> 'origine' FROM aff), 'grille');
SELECT pg_temp.ok('absence saisie à la main : sans origine',
  (SELECT COALESCE(a -> 'absences' -> 'abs-ana-conges' ->> 'origine', '-') FROM aff), '-');

-- 3. Un partenaire (pas de l'équipe) ne lit rien ; personne ne peut appeler la recopie directement.
SELECT pg_temp.ok('partenaire : rien', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c1',
  $q$SELECT public.affichage_pilote('pilote-x')::text$q$), '∅');
SELECT pg_temp.ok('anonyme : pas d''accès', pg_temp.en('anon', NULL, $q$SELECT public.affichage_pilote('pilote-x')::text$q$), 'refusé');
SELECT pg_temp.ok('recopie directe refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.importer_pilote_complements('pilote-x', '{}')::text$q$), 'refusé');

-- 4. Historique : détails des propositions (fusion, création, rejet) et avant / après du journal.
CREATE TEMP TABLE histo AS SELECT NULL::jsonb AS h;
GRANT ALL ON histo TO PUBLIC;
UPDATE histo SET h = pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.historique_pilote((SELECT id FROM projets WHERE ref_externe = 'pilote-x'))::text$q$)::jsonb;
SELECT pg_temp.ok('fusion : tâche gardée, tâche retirée, titre retenu, confiance',
  (SELECT (x -> 'details' ->> 'garder') || ' ' || (x -> 'details' ->> 'retirer') || ' ' || (x -> 'details' -> 'modification' ->> 'title')
     || ' ' || (x -> 'details' ->> 'confiance') FROM histo, jsonb_array_elements(h) x WHERE x ->> 'ref' = 'p:p-test-fusion'),
  'GOUV-01 GOUV-02 Préparer l''AG haute');
SELECT pg_temp.ok('création rejetée : tâche proposée, motif, extrait',
  (SELECT (x -> 'details' -> 'tache_proposee' ->> 'title') || ' / ' || (x -> 'details' ->> 'motif_rejet') || ' / ' || (x -> 'details' ->> 'extrait')
   FROM histo, jsonb_array_elements(h) x WHERE x ->> 'ref' = 'p:p-test-badges'),
  'Commander les badges du réseau / Déjà prévu ailleurs / Badges.');
SELECT pg_temp.ok('journal : avant, après, annulation',
  (SELECT (x -> 'details' -> 'avant' ->> 'end') || ' → ' || (x -> 'details' -> 'apres' ->> 'end') || ' ' || (x -> 'details' ->> 'annule_le')
   FROM histo, jsonb_array_elements(h) x WHERE x ->> 'ref' = 'j:j-test-ap'),
  '2027-02-28 → 2027-03-31 2026-11-27T11:00:00Z');
SELECT pg_temp.ok('source toujours à part (pas dans les détails)',
  (SELECT ((x -> 'details') ? 'source')::text || ' ' || (x -> 'source' ->> 'label') FROM histo, jsonb_array_elements(h) x WHERE x ->> 'ref' = 'p:p-test-charte'),
  'false PV de test · 26/11');

-- 5. L'export est la liste complète : un point retiré dans l'artefact disparaît à la synchronisation suivante.
SET ROLE service_role;
SELECT public.importer_pilote_missions('pilote-x', (SELECT jsonb_set(e, '{hebdo_points}', (e -> 'hebdo_points') - 0) FROM t_export)) IS NOT NULL;
RESET ROLE;
SELECT pg_temp.ok('point retiré : retiré ici', (SELECT string_agg(ref, ' ') FROM pilote_complements WHERE source = 'pilote-x' AND type = 'hebdo'),
  'hp-test-grange');

-- 6. Export d'avant le contrat (sans version) : les points pour l'hebdo sont gardés aussi.
SET ROLE service_role;
TRUNCATE bilan;
INSERT INTO bilan SELECT public.importer_pilote_missions('pilote-y', (SELECT jsonb_build_object('exported_at', '2026-11-26T09:00:00Z',
  'missions', '[]'::jsonb, 'tasks', '[{"id": "GOUV-01", "title": "AG", "notes": "Note"}]'::jsonb,
  'hebdo_points', '[{"id": "hp-y", "kind": "news", "title": "Info", "status": "open"}]'::jsonb)));
RESET ROLE;
SELECT pg_temp.ok('avant le contrat : point gardé', (SELECT (b ->> 'version') || ' ' || (b ->> 'points_hebdo') FROM bilan), '0 1');
DROP TABLE public.t_export;
