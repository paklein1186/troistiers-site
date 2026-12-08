-- Activation par le référent (option B du 8/12) et veto de la coordination.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a4', 'ref@ex.org', 'Référente', 'adherent', NULL);
RESET ROLE;
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
CREATE FUNCTION pg_temp.essai(p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  EXECUTE p_sql INTO r; RETURN COALESCE(r, '∅');
EXCEPTION WHEN insufficient_privilege OR check_violation OR no_data_found THEN RETURN 'refusé';
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
\set coord '''00000000-0000-0000-0000-0000000000a1'''
\set adh '''00000000-0000-0000-0000-0000000000a2'''
\set ref '''00000000-0000-0000-0000-0000000000a4'''
CREATE TEMP TABLE n (k text, v text); GRANT ALL ON n TO PUBLIC;
SET ROLE service_role;
INSERT INTO n SELECT 'c', public.creer_projet_manuel('Schémas de développement communaux', 'gt', 'membres', NULL, :coord)::text;
INSERT INTO n SELECT 'p', (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid);
\set p '(SELECT v FROM n WHERE k = ''p'')::uuid'
\set c '(SELECT v FROM n WHERE k = ''c'')::uuid'
SELECT public.designer_equipe_projet(:p, :ref, 'referent', :coord);
SELECT public.designer_equipe_projet(:p, :adh, 'partie_prenante', :ref);
SELECT pg_temp.ok('référent : peut ouvrir l''écran, comme référent', (SELECT a ->> 'par' FROM public.activation_quete(:p, :ref) a), 'referent');
SELECT pg_temp.ok('coordination : comme coordination', (SELECT a ->> 'par' FROM public.activation_quete(:p, :coord) a), 'coordination');
SELECT pg_temp.ok('partie prenante : refusé', pg_temp.essai(format('SELECT public.activation_quete(%L, %L)::text', (SELECT v FROM n WHERE k = 'p'), :adh)), 'refusé');
SELECT pg_temp.ok('référent sans cadre : un manque (le cadre)', (SELECT (a -> 'manques')::text FROM public.activation_quete(:p, :ref) a), '["publier le cadre pour rejoindre"]');
SELECT public.publier_cadre(:c, 'Aider les communes.', '{"type_groupe": "transparent"}', '[]', :ref);
SELECT pg_temp.ok('partie prenante : n''enregistre pas', pg_temp.essai(format('SELECT public.enregistrer_activation_quete(%L, %L, NULL, NULL, %L)::text',
  (SELECT v FROM n WHERE k = 'p'), '22222222-2222-2222-2222-222222222222', :adh)), 'refusé');
SELECT public.enregistrer_activation_quete(:p, '22222222-2222-2222-2222-222222222222', NULL, NULL, :ref);
SELECT pg_temp.ok('activée par le référent : noté', (SELECT active_comme || ',' || (active_par = :ref::uuid)::text FROM public.chantiers WHERE id = :c), 'referent,true');
SELECT pg_temp.ok('quête active : gestes possibles', public.quete_active_du_projet(:p)::text, '22222222-2222-2222-2222-222222222222');
SELECT pg_temp.ok('coordination prévenue', (SELECT (:coord::uuid = ANY (public.coordination_a_prevenir()))::text), 'true');
SELECT pg_temp.ok('vue de la coordination : la quête y figure', (SELECT x ->> 'active_comme' FROM jsonb_array_elements(public.quetes_activees(:coord)) x), 'referent');
SELECT pg_temp.ok('veto : réservé à la coordination', pg_temp.essai(format('SELECT public.veto_quete(%L, %L, NULL, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'suspendre', :ref)), 'refusé');
SELECT pg_temp.ok('reprendre sans suspension : refusé', pg_temp.essai(format('SELECT public.veto_quete(%L, %L, NULL, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'reprendre', :coord)), 'refusé');
SELECT public.veto_quete(:p, 'suspendre', 'À revoir avec le lieu', :coord);
SELECT pg_temp.ok('suspendue : plus de gestes', COALESCE(public.quete_active_du_projet(:p)::text, '∅'), '∅');
SELECT pg_temp.ok('suspendue : motif visible sur l''écran', (SELECT a ->> 'veto' || ',' || (a ->> 'veto_motif') FROM public.activation_quete(:p, :ref) a), 'suspendue,À revoir avec le lieu');
SELECT pg_temp.ok('gestes refusés pendant la suspension', pg_temp.essai(format('SELECT public.geste_quete(%L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'mise_a_jour', 'x', :ref)), 'refusé');
SELECT public.veto_quete(:p, 'reprendre', NULL, :coord);
SELECT pg_temp.ok('reprise : gestes rouverts', public.quete_active_du_projet(:p)::text, '22222222-2222-2222-2222-222222222222');
SELECT public.veto_quete(:p, 'archiver', NULL, :coord);
SELECT pg_temp.ok('archivée : plus rien', pg_temp.essai(format('SELECT public.veto_quete(%L, %L, NULL, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'reprendre', :coord)), 'refusé');
SELECT pg_temp.ok('archivée : plus de gestes', COALESCE(public.quete_active_du_projet(:p)::text, '∅'), '∅');
RESET ROLE;
