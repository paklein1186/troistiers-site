-- Perméabilité, étape 3 : ce qui revient de ChangeTheGame (integrer_retours_ctg) et ce que l'envoi en fait.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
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
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
CREATE FUNCTION pg_temp.c(p_id text) RETURNS jsonb LANGUAGE sql AS $$ SELECT public.contenu_ctg(p_id::uuid) $$;
CREATE FUNCTION pg_temp.integrer(p_projet text, p_quete text, p jsonb) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  SET LOCAL ROLE service_role;
  RETURN public.integrer_retours_ctg(p_projet::uuid, p_quete::uuid, p)::text;
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coord', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adh', 'adherent', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;

-- P1 : projet tenu par le site, relié à sa quête. P2 : copie du Pilote (lecture seule).
INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, ctg_quete_id, ctg_publie_le) VALUES
  ('66666666-0000-0000-0000-000000000001', 'mission', 'Journée', 'transparent', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000001', now());
INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, ctg_quete_id, ctg_publie_le, source_pilote, ref_externe) VALUES
  ('66666666-0000-0000-0000-000000000002', 'mission', 'Mission du Pilote', 'transparent', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000002', now(), 'pilote-r', 'pilote-r:mission:M1');
SET tt.publication_auto = 'on';
UPDATE projets SET ctg_lien_auto = true WHERE id IN ('66666666-0000-0000-0000-000000000001', '66666666-0000-0000-0000-000000000002');
RESET tt.publication_auto;
INSERT INTO taches (id, projet_id, titre, provenance, ouverte_contribution, statut) VALUES
  ('77777777-0000-0000-0000-000000000001', '66666666-0000-0000-0000-000000000001', 'Atelier', 'site', true, 'a_faire'),
  ('77777777-0000-0000-0000-000000000002', '66666666-0000-0000-0000-000000000001', 'Devis', 'site', false, 'bloque');
INSERT INTO taches (id, projet_id, titre, provenance, ref_externe, statut) VALUES
  ('77777777-0000-0000-0000-000000000003', '66666666-0000-0000-0000-000000000002', 'Salle', 'pilote', 'T-1', 'a_faire');
UPDATE projets SET synchro_externe = true WHERE id = '66666666-0000-0000-0000-000000000002';

SELECT pg_temp.ok('navigateur refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.integrer_retours_ctg('66666666-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', '{}')::text$q$), 'refusé');
SELECT pg_temp.ok('quête d''un autre projet refusée', pg_temp.en('service_role', NULL,
  $q$SELECT public.integrer_retours_ctg('66666666-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000002', '{}')::text$q$), 'refusé');

-- Projet du site : tâche prise et cochée, tâche bloquée prise, tâche née sur CTG, heures, décision, message.
SELECT pg_temp.integrer('66666666-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', $j${
  "taches": [
    {"subtask_id": "s1", "id": "77777777-0000-0000-0000-000000000001", "statut": "DONE", "maj_le": "2026-12-04T10:00:00Z",
     "assignes": [{"profil_id": "00000000-0000-0000-0000-0000000000b2", "nom": "Adh"}, {"profil_id": "00000000-0000-0000-0000-0000000000ee", "nom": "Inconnue"}],
     "cochee_par": {"profil_id": "00000000-0000-0000-0000-0000000000b2", "nom": "Adh"}},
    {"subtask_id": "s2", "id": "77777777-0000-0000-0000-000000000002", "statut": "TODO", "maj_le": "2026-12-04T10:00:00Z",
     "assignes": [{"profil_id": "00000000-0000-0000-0000-0000000000a1", "nom": "Coord"}]},
    {"subtask_id": "s3", "id": null, "statut": "TODO", "titre": "Née sur CTG"}],
  "heures": [
    {"id": "h1", "tache": "77777777-0000-0000-0000-000000000001", "personne": {"profil_id": "00000000-0000-0000-0000-0000000000b2"}, "heures": 2.5, "declare_le": "2026-12-04T09:00:00Z"},
    {"id": "h2", "tache": null, "heures": 1},
    {"id": "h3", "tache": "77777777-0000-0000-0000-000000000001", "heures": 1, "statut": "REJECTED"}],
  "decisions": [{"id": "d1", "question": "Date de l'atelier ?", "statut": "OPEN", "niveau": "contributeur", "creee_le": "2026-12-03T09:00:00Z"}],
  "messages": [{"id": "m1", "auteur": {"profil_id": "00000000-0000-0000-0000-0000000000a1", "nom": "Coord"}, "extrait": "Bonjour", "niveau": "lead", "ecrit_le": "2026-12-03T10:00:00Z"},
               {"id": "m2", "extrait": "Sans niveau"}]
}$j$);
SELECT pg_temp.ok('tâche cochée sur CTG : faite dans la base', (SELECT statut FROM taches WHERE id = '77777777-0000-0000-0000-000000000001'), 'fait');
SELECT pg_temp.ok('prise sur CTG : responsable connue ajoutée', (SELECT responsables::text FROM taches WHERE id = '77777777-0000-0000-0000-000000000001'),
  '{00000000-0000-0000-0000-0000000000b2}');
SELECT pg_temp.ok('« bloqué » gardé (CTG ne le connaît pas)', (SELECT statut FROM taches WHERE id = '77777777-0000-0000-0000-000000000002'), 'bloque');
SELECT pg_temp.ok('tâche née sur CTG : pas adoptée', (SELECT count(*)::text FROM taches WHERE projet_id = '66666666-0000-0000-0000-000000000001'), '2');
SELECT pg_temp.ok('heures : seulement sur une tâche, pas les refusées', (SELECT string_agg(heures || ':' || provenance || ':' || COALESCE(personne_id::text, '∅'), ',') FROM heures_taches), '2.50:ctg:00000000-0000-0000-0000-0000000000b2');
SELECT pg_temp.ok('événements gardés avec leur niveau', (SELECT string_agg(type || ':' || niveau, ',' ORDER BY type, ref_ctg) FROM evenements_ctg WHERE type IN ('decision', 'message')), 'decision:contributeur,message:lead');
SELECT pg_temp.ok('tâche : événement au niveau de sa visibilité', (SELECT string_agg(niveau, ',' ORDER BY ref_ctg) FROM evenements_ctg WHERE type = 'tache'), 'suivi,equipe');
SELECT pg_temp.ok('envoi suivant : cochée et prise, rien n''est défait', (SELECT (t ->> 'statut') || ' ' || (t -> 'assignes')::text
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches') t WHERE t ->> 'id' = '77777777-0000-0000-0000-000000000001'),
  'DONE ["00000000-0000-0000-0000-0000000000b2"]');
SELECT pg_temp.ok('envoi suivant : prise sur une tâche bloquée, gardée', (SELECT (t -> 'assignes')::text
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches') t WHERE t ->> 'id' = '77777777-0000-0000-0000-000000000002'),
  '["00000000-0000-0000-0000-0000000000a1"]');
-- Deux fois la même déclaration : une seule fois.
SELECT pg_temp.integrer('66666666-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001',
  '{"heures": [{"id": "h1", "tache": "77777777-0000-0000-0000-000000000001", "heures": 2.5}]}');
SELECT pg_temp.ok('heures : une déclaration n''arrive qu''une fois', (SELECT count(*)::text FROM heures_taches), '1');
-- La base l'emporte : la coordination rouvre la tâche ; l'envoi suit la base.
UPDATE taches SET statut = 'en_cours' WHERE id = '77777777-0000-0000-0000-000000000001';
SELECT pg_temp.ok('la base change le statut : elle l''emporte', (SELECT t ->> 'statut'
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches') t WHERE t ->> 'id' = '77777777-0000-0000-0000-000000000001'), 'IN_PROGRESS');

-- Copie du Pilote : la tâche n'est pas touchée, le retour va au journal, l'envoi garde l'état de CTG.
SELECT pg_temp.integrer('66666666-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000002', $j${
  "taches": [{"subtask_id": "s9", "id": "77777777-0000-0000-0000-000000000003", "statut": "DONE", "maj_le": "2026-12-04T11:00:00Z",
              "assignes": [{"profil_id": "00000000-0000-0000-0000-0000000000b2"}], "cochee_par": {"profil_id": "00000000-0000-0000-0000-0000000000b2"}}]}$j$);
SELECT pg_temp.ok('copie du Pilote : tâche intacte', (SELECT statut FROM taches WHERE id = '77777777-0000-0000-0000-000000000003'), 'a_faire');
SELECT pg_temp.ok('copie du Pilote : retours en file (statut, prise)', (SELECT string_agg(action || ':' || provenance || ':' || COALESCE(valeur ->> 'statut', texte), ',' ORDER BY action DESC)
  FROM pilote_retours WHERE projet_id = '66666666-0000-0000-0000-000000000002'), 'statut_tache:ctg:fait,commentaire:ctg:Prise sur ChangeTheGame par Adh.');
SELECT pg_temp.ok('copie du Pilote : l''envoi garde l''état de CTG', (SELECT (t ->> 'statut') || ' ' || (t -> 'assignes')::text
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000002') -> 'taches') t), 'DONE ["00000000-0000-0000-0000-0000000000b2"]');
-- Relu deux fois : pas de retour en double.
SELECT pg_temp.integrer('66666666-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000002', $j${
  "taches": [{"subtask_id": "s9", "id": "77777777-0000-0000-0000-000000000003", "statut": "DONE",
              "assignes": [{"profil_id": "00000000-0000-0000-0000-0000000000b2"}]}]}$j$);
SELECT pg_temp.ok('copie du Pilote : pas de retour en double', (SELECT count(*)::text FROM pilote_retours WHERE projet_id = '66666666-0000-0000-0000-000000000002'), '2');
SELECT pg_temp.ok('journal du Pilote : provenance ctg', pg_temp.en('service_role', NULL,
  $q$SELECT string_agg(DISTINCT r ->> 'provenance', ',') FROM jsonb_array_elements(public.journal_retours_pilote('pilote-r', '00000000-0000-0000-0000-0000000000a1') -> 'retours') r$q$), 'ctg');

-- Curseur de lecture : n'avance jamais en arrière.
SET ROLE service_role;
SELECT public.noter_curseur_ctg('retours', '2026-12-04T10:00:00Z');
SELECT public.noter_curseur_ctg('retours', '2026-12-01T10:00:00Z');
RESET ROLE;
SELECT pg_temp.ok('curseur : jamais en arrière', pg_temp.en('service_role', NULL, $q$SELECT public.curseur_ctg('retours')::text$q$), '2026-12-04 10:00:00+00');
