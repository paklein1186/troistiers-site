-- Activation complète (9/12) : pressenties, mode d'entrée, acceptation du cadre, versements notés.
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
SELECT public.publier_cadre(:c, 'Aider les communes.', '{"type_groupe": "transparent", "reunions": "regulieres"}', '["Anne", "Bruno"]', :ref);
SELECT public.regler_adhesion_chantier(:c, 'sous_validation', :ref);
SELECT pg_temp.ok('pressenties jointes au cadre', (SELECT (a -> 'cadre' -> 'pressenties')::text FROM public.activation_quete(:p, :ref) a), '["Anne", "Bruno"]');
SELECT pg_temp.ok('mode d''entrée', (SELECT a ->> 'mode_entree' FROM public.activation_quete(:p, :ref) a), 'sous_validation');
SELECT pg_temp.ok('date d''acceptation du cadre par personne (clé présente)',
  (SELECT bool_and(x ? 'cadre_accepte_le')::text FROM public.activation_quete(:p, :ref) a, jsonb_array_elements(a -> 'personnes') x), 'true');
SELECT pg_temp.ok('rien de versé au départ', (SELECT (a ->> 'cadre_verse_le') IS NULL AND (a ->> 'liens_verses_le') IS NULL FROM public.activation_quete(:p, :ref) a)::text, 'true');
SELECT public.noter_versement_ctg(:p, 'cadre');
SELECT pg_temp.ok('cadre versé noté, liens pas encore', (SELECT ((a ->> 'cadre_verse_le') IS NOT NULL)::text || ',' || ((a ->> 'liens_verses_le') IS NULL)::text FROM public.activation_quete(:p, :ref) a), 'true,true');
SELECT pg_temp.ok('versement inconnu : refusé', pg_temp.essai(format('SELECT public.noter_versement_ctg(%L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'tout')), 'refusé');
RESET ROLE;
