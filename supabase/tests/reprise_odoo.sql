-- Reprise des cotisations Odoo (option C du 10/12) : demande, liste privée, marquage, retour en arrière.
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

INSERT INTO cotisations_odoo (reference, client, montant, plan, statut, debut, prochaine_facture)
VALUES ('S00001', 'Lieu Test, Camille Essai', 100, 'Annuel', 'En cours', '2025-01-01', '2026-01-01'),
       ('S00002', 'Dominique Exemple', 60, 'Annuel', 'En cours', '2025-03-01', '2026-03-01');
SELECT pg_temp.ok('demande de reprise déposée', pg_temp.en('service_role', NULL,
  $q$SELECT (public.deposer_message('reprise_odoo', 'Camille Essai', 'c@ex.org', '{"pour":"Une structure","structure":"Lieu Test"}', '00000000-0000-0000-0000-0000000000b2') IS NOT NULL)::text$q$), 'true');
SELECT set_config('test.msg', (SELECT id::text FROM messages_site WHERE type = 'reprise_odoo'), false) IS NOT NULL AS _ \g /dev/null
SELECT pg_temp.ok('lecture directe de la liste Odoo : rien', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT count(*)::text FROM cotisations_odoo$q$), 'refusé');
SELECT pg_temp.ok('liste Odoo refusée à l''adhérente', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.cotisations_odoo_liste()::text$q$), 'refusé');
SELECT pg_temp.ok('la coordination lit la liste Odoo', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT jsonb_array_length(public.cotisations_odoo_liste())::text$q$), '2');
SELECT pg_temp.ok('l''adhérente ne marque rien', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.marquer_cotisation_reprise('S00001', current_setting('test.msg')::uuid)::text$q$), 'refusé');
SELECT pg_temp.ok('la coordination marque la reprise', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.marquer_cotisation_reprise('S00001', current_setting('test.msg')::uuid)::text$q$), '∅');
SELECT pg_temp.ok('reprise liée à la demande', (SELECT (repris_message::text = current_setting('test.msg') AND repris_le IS NOT NULL)::text FROM cotisations_odoo WHERE reference = 'S00001'), 'true');
SELECT pg_temp.ok('annuler la reprise', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.marquer_cotisation_reprise('S00001', NULL, false)::text$q$), '∅');
SELECT pg_temp.ok('annulée', (SELECT (repris_le IS NULL AND repris_message IS NULL)::text FROM cotisations_odoo WHERE reference = 'S00001'), 'true');
SELECT pg_temp.ok('référence inconnue refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.marquer_cotisation_reprise('S99999', NULL)::text$q$), 'refusé');
\i supabase/rollbacks/20261210170000_reprise_odoo.sql
SELECT pg_temp.ok('retour en arrière : demande gardée comme contact', (SELECT champs->>'demande_origine' FROM messages_site WHERE type = 'contact' AND champs ? 'demande_origine'), 'reprise_odoo');
