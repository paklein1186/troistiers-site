-- Gestes vers la quête (projet à quête activée) et rappels du lundi.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set export `cat tests/fixtures/pilote-v1-1-exemple.json`
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a4', 'ref@ex.org', 'Référente', 'adherent', NULL);
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
SELECT public.importer_pilote_missions('pilote-x', :'export'::jsonb) IS NOT NULL;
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
SELECT public.capter_missions_pilote(:coord) >= 0;
INSERT INTO n SELECT 'champ', (c ->> 'id') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote' ORDER BY c ->> 'titre' LIMIT 1;
INSERT INTO n SELECT 'c', public.qualifier_champ((SELECT v FROM n WHERE k = 'champ')::uuid, NULL, 'gt', 'membres', :coord)::text;
INSERT INTO n SELECT 'p', (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid);
\set p '(SELECT v FROM n WHERE k = ''p'')::uuid'
SELECT public.capter_evolutions_pilote();
UPDATE public.projets SET fiche = fiche || jsonb_build_object('demandes', E'- Trouver une salle à Namur\n- Un graphiste') WHERE id = :p;
SELECT public.capter_evolutions_pilote();
SELECT pg_temp.ok('sans référent : rappel à la coordination',
  (SELECT string_agg(r ->> 'profil', ',') FROM jsonb_array_elements(public.rappels_a_valider()) r), '00000000-0000-0000-0000-0000000000a1');
SELECT pg_temp.ok('coordination : compte les nouveautés, pas leurs sortes', (SELECT x ->> 'n' FROM jsonb_array_elements(public.evolutions_a_valider(:coord)) x LIMIT 1), '2');
SELECT public.designer_equipe_projet(:p, :ref, 'referent', :coord);
SELECT pg_temp.ok('avec référente : rappel à elle seule, deux besoins',
  (SELECT string_agg((r ->> 'profil') || ':' || (r -> 'projets' -> 0 ->> 'n'), ',') FROM jsonb_array_elements(public.rappels_a_valider()) r),
  '00000000-0000-0000-0000-0000000000a4:2');
SELECT pg_temp.ok('pas de quête : la file le dit', COALESCE(public.evolutions_projet(:p, :ref) ->> 'quete', '∅'), '∅');
SELECT pg_temp.ok('pas de quête : pas de geste', pg_temp.essai(format('SELECT public.geste_quete(%L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'mise_a_jour', 'x', :ref)), 'refusé');
-- Quête activée depuis le site.
SELECT public.publier_cadre((SELECT v FROM n WHERE k = 'c')::uuid, 'Intention.', '{}', '[]', :ref);
SELECT public.enregistrer_activation_quete(:p, '22222222-2222-2222-2222-222222222222', NULL, NULL, :coord);
SELECT pg_temp.ok('quête active lue par la file', public.evolutions_projet(:p, :ref) ->> 'quete', '22222222-2222-2222-2222-222222222222');
SELECT pg_temp.ok('adhérente : pas de geste', pg_temp.essai(format('SELECT public.geste_quete(%L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'mise_a_jour', 'x', :adh)), 'refusé');
SELECT pg_temp.ok('référente : geste autorisé', public.geste_quete(:p, 'mise_a_jour', 'Réunion faite.', :ref)::text, '22222222-2222-2222-2222-222222222222');
INSERT INTO n SELECT 'b', id::text FROM public.evolutions_projet WHERE projet_id = :p AND statut = 'en_attente' ORDER BY apres LIMIT 1;
INSERT INTO n SELECT 'd', public.decider_evolution((SELECT v FROM n WHERE k = 'b')::uuid, 'valider', NULL, :ref)::text;
SELECT pg_temp.ok('valider renvoie la quête et le besoin créé',
  (SELECT (d ->> 'quete') || ',' || ((d ->> 'besoin') IS NOT NULL)::text FROM (SELECT v::jsonb d FROM n WHERE k = 'd') x), '22222222-2222-2222-2222-222222222222,true');
SELECT public.noter_evolution_ctg((SELECT v FROM n WHERE k = 'b')::uuid, NULL);
SELECT pg_temp.ok('envoi noté, besoin versé',
  (SELECT (ctg_envoye_le IS NOT NULL)::text FROM public.evolutions_projet WHERE id = (SELECT v FROM n WHERE k = 'b')::uuid) || ','
  || (SELECT (verse_ctg_le IS NOT NULL)::text FROM public.besoins_projet WHERE id = (SELECT (v::jsonb ->> 'besoin')::uuid FROM n WHERE k = 'd')), 'true,true');
SELECT pg_temp.ok('écarter ne renvoie pas de quête',
  (SELECT COALESCE(public.decider_evolution(id, 'ecarter', NULL, :ref) ->> 'quete', '∅') FROM public.evolutions_projet WHERE projet_id = :p AND statut = 'en_attente' LIMIT 1), '∅');
-- Réunions et décisions (point 3) : tracées, mêmes droits.
SELECT pg_temp.ok('référente : réunion tracée', public.geste_quete(:p, 'reunion', 'Point mensuel', :ref)::text, '22222222-2222-2222-2222-222222222222');
SELECT pg_temp.ok('référente : décision tracée', public.geste_quete(:p, 'decision', 'Choix du lieu', :ref)::text, '22222222-2222-2222-2222-222222222222');
SELECT pg_temp.ok('adhérente : pas de réunion', pg_temp.essai(format('SELECT public.geste_quete(%L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'reunion', 'x', :adh)), 'refusé');
SELECT pg_temp.ok('geste inconnu refusé', pg_temp.essai(format('SELECT public.geste_quete(%L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'p'), 'vote', 'x', :ref)), 'refusé');
