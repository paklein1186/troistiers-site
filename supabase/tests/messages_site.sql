-- Messages des formulaires de partage (1er décembre 2026).
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adhérente', 'citoyen', NULL);
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
RESET ROLE;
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
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

SELECT pg_temp.ok('dépôt par le serveur, visiteur anonyme', pg_temp.en('service_role', NULL,
  $q$SELECT (public.deposer_message('contact', ' Alice ', 'Alice@Ex.org', '{"demande":"Un lieu à Namur"}') IS NOT NULL)::text$q$), 'true');
SELECT pg_temp.ok('dépôt par une adhérente connectée : relié à sa fiche', pg_temp.en('service_role', NULL,
  $q$SELECT (public.deposer_message('ressource', 'Adhérente', 'adh@ex.org', '{"lien":"https://ex.org"}', '00000000-0000-0000-0000-0000000000b2') IS NOT NULL)::text$q$), 'true');
SELECT pg_temp.ok('nom et e-mail nettoyés', (SELECT nom || ' ' || email FROM messages_site WHERE type = 'contact'), 'Alice alice@ex.org');
SELECT pg_temp.ok('dépôt direct par un compte connecté : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.deposer_message('contact', 'X', 'x@ex.org', '{}')::text$q$), 'refusé');
SELECT pg_temp.ok('type inconnu : refusé', pg_temp.en('service_role', NULL,
  $q$SELECT public.deposer_message('spam', 'X', 'x@ex.org', '{}')::text$q$), 'refusé');
SELECT pg_temp.ok('e-mail invalide : refusé', pg_temp.en('service_role', NULL,
  $q$SELECT public.deposer_message('contact', 'X', 'pas-un-mail', '{}')::text$q$), 'refusé');
SELECT pg_temp.ok('lecture directe de la table : rien (aucune politique)', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT count(*)::text FROM messages_site$q$), '0');
SELECT set_config('test.msg', (SELECT id::text FROM messages_site WHERE type = 'contact'), false) IS NOT NULL AS _ \g /dev/null
SELECT pg_temp.ok('boîte : la coordination voit 2 messages', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT jsonb_array_length(public.messages_site_liste())::text$q$), '2');
SELECT pg_temp.ok('boîte refusée à l''adhérente', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.messages_site_liste()::text$q$), 'refusé');
SELECT pg_temp.ok('compteur coordination / adhérente', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.nb_messages_nouveaux()::text$q$) || ' / ' || pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.nb_messages_nouveaux()::text$q$), '2 / 0');
SELECT pg_temp.ok('l''adhérente ne traite pas', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.traiter_message(current_setting('test.msg')::uuid, 'traite')::text$q$), 'refusé');
SELECT pg_temp.ok('la coordination traite, avec une note', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.traiter_message(current_setting('test.msg')::uuid, 'traite', 'Rappelée le 2/12')::text$q$), '∅');
SELECT pg_temp.ok('traité : statut, note, auteur', (SELECT statut || ' ' || note || ' ' || (traite_par IS NOT NULL) FROM messages_site WHERE type = 'contact'),
  'traite Rappelée le 2/12 true');
SELECT pg_temp.ok('boîte ouverte : 1 ; traités : 1', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT jsonb_array_length(public.messages_site_liste())::text || ' ; ' || jsonb_array_length(public.messages_site_liste(NULL, 'traite'))::text$q$), '1 ; 1');
SELECT pg_temp.ok('effacement définitif', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.traiter_message(current_setting('test.msg')::uuid, 'efface')::text$q$), '∅');
SELECT pg_temp.ok('plus de trace du message effacé', (SELECT count(*)::text FROM messages_site WHERE type = 'contact'), '0');
