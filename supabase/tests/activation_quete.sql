-- Activation d'une quête (coordination) : écran pré-rempli, conditions, enregistrement de la quête créée.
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
SELECT pg_temp.ok('membre : refusé', pg_temp.essai(format('SELECT public.activation_quete(%L, %L)::text', (SELECT v FROM n WHERE k = 'p'), :adh)), 'refusé');
SELECT pg_temp.ok('sans référent ni cadre : deux manques',
  (SELECT jsonb_array_length(a -> 'manques')::text FROM public.activation_quete(:p, :coord) a), '2');
SELECT public.designer_equipe_projet(:p, :ref, 'referent', :coord);
SELECT public.designer_equipe_projet(:p, :adh, 'partie_prenante', :ref);
SELECT public.regler_droit_membre(:p, :adh, 'lecture', :ref);
SELECT public.publier_cadre(:c, 'Aider les communes à écrire leur schéma.', '{"type_groupe": "transparent"}', '[]', :ref);
SELECT public.ecrire_besoin(:p, NULL, 'Urbanistes bénévoles', NULL, 'SKILLS', 'OPEN', true, false, :ref);
SELECT public.ecrire_besoin(:p, NULL, 'Salle à Namur', NULL, 'PLACE', 'OPEN', false, false, :ref);
SELECT pg_temp.ok('prêt : aucun manque', (SELECT (a -> 'manques')::text FROM public.activation_quete(:p, :coord) a), '[]');
-- Transparent : la visibilité suit le gradient (publique seulement quand le titre l'est, sinon membres à partir de N2).
SELECT pg_temp.ok('groupe transparent : quête ouverte aux membres (gradient de l''étape)', (SELECT a -> 'visibilite' ->> 'mode' FROM public.activation_quete(:p, :coord) a), 'membres');
SELECT pg_temp.ok('niveaux proposés : lead, suivi (lecture seule)',
  (SELECT string_agg(x ->> 'niveau', ',' ORDER BY x ->> 'niveau') FROM public.activation_quete(:p, :coord) a, jsonb_array_elements(a -> 'personnes') x), 'lead,suivi');
SELECT pg_temp.ok('deux besoins à verser', (SELECT jsonb_array_length(a -> 'besoins')::text FROM public.activation_quete(:p, :coord) a), '2');
SELECT pg_temp.ok('cadre v1 joint', (SELECT a -> 'cadre' ->> 'version' FROM public.activation_quete(:p, :coord) a), '1');
-- Groupe fermé : jamais publique, seulement réservée à l'équipe.
SELECT public.publier_cadre(:c, 'Aider les communes à écrire leur schéma.', '{"type_groupe": "ferme"}', '[]', :ref);
SELECT pg_temp.ok('groupe fermé : quête réservée à l''équipe', (SELECT a -> 'visibilite' ->> 'mode' FROM public.activation_quete(:p, :coord) a), 'equipe');
-- Enregistrement de la quête créée.
SELECT pg_temp.ok('membre : ne l''enregistre pas', pg_temp.essai(format('SELECT public.enregistrer_activation_quete(%L, %L, NULL, NULL, %L)::text',
  (SELECT v FROM n WHERE k = 'p'), '11111111-1111-1111-1111-111111111111', :adh)), 'refusé');
SELECT public.enregistrer_activation_quete(:p, '11111111-1111-1111-1111-111111111111',
  ARRAY(SELECT id FROM public.besoins_projet WHERE projet_id = :p AND public), ARRAY[:adh::uuid], :coord);
SELECT pg_temp.ok('quête gardée des deux côtés', (SELECT ctg_quest_id::text FROM public.chantiers WHERE id = :c) || ','
  || (SELECT ctg_quete_id::text FROM public.projets WHERE id = :p), '11111111-1111-1111-1111-111111111111,11111111-1111-1111-1111-111111111111');
SELECT pg_temp.ok('besoin versé : plus à verser', (SELECT jsonb_array_length(a -> 'besoins')::text FROM public.activation_quete(:p, :coord) a), '1');
SELECT pg_temp.ok('personne notée prévenue', (SELECT (informe_le IS NOT NULL)::text FROM public.chantier_membres WHERE chantier_id = :c AND personne_id = :adh), 'true');
SELECT pg_temp.ok('l''écran renvoie la quête', (SELECT a ->> 'quete' FROM public.activation_quete(:p, :coord) a), '11111111-1111-1111-1111-111111111111');
-- Une quête déjà reliée à un autre projet est refusée.
INSERT INTO n SELECT 'c3', public.creer_projet_manuel('Autre', 'gt', 'membres', NULL, :coord)::text;
SELECT pg_temp.ok('quête déjà prise : refusé', pg_temp.essai(format('SELECT public.enregistrer_activation_quete(%L, %L, NULL, NULL, %L)::text',
  (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c3')::uuid), '11111111-1111-1111-1111-111111111111', :coord)), 'refusé');
