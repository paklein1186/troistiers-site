-- Demandes de badge (Handbook du 3/12) : deux nouveaux types de message, et leur retour en arrière.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
SET ROLE service_role;
SELECT pg_temp.ok('demande de carte Accompagnant déposée', CASE WHEN public.deposer_message('carte_accompagnant', 'A', 'a@ex.org', '{"parcours":"x"}') IS NOT NULL THEN 'oui' END, 'oui');
SELECT pg_temp.ok('demande pour devenir effectif déposée', CASE WHEN public.deposer_message('effectif', 'E', 'e@ex.org', '{"motivation":"x"}') IS NOT NULL THEN 'oui' END, 'oui');
RESET ROLE;
DO $$ BEGIN INSERT INTO messages_site (type, nom, email) VALUES ('autre', 'X', 'x@ex.org'); RAISE NOTICE 'accepté';
EXCEPTION WHEN check_violation THEN NULL; END $$;
SELECT pg_temp.ok('type inconnu refusé', (SELECT count(*)::text FROM messages_site WHERE type = 'autre'), '0');
\i supabase/rollbacks/20261203170000_demandes_badges.sql
SELECT pg_temp.ok('retour en arrière : demandes gardées comme contacts', (SELECT string_agg(champs->>'demande_origine', ' ' ORDER BY champs->>'demande_origine') FROM messages_site WHERE type = 'contact'), 'carte_accompagnant effectif');
