-- Chantiers, étape 1 du pont : identités, territoires (option A du 8/12).
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'pa@ex.org', 'Pierre-Alexandre Test', 'equipe', NULL);
RESET ROLE;
DELETE FROM badge_attributions WHERE personne_id::text LIKE '00000000-0000-0000-0000-0000000000c%';
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES
  ('00000000-0000-0000-0000-0000000000c1', 'coordination', 'manuel'),
  ('00000000-0000-0000-0000-0000000000c2', 'adherent', 'manuel') ON CONFLICT DO NOTHING;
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
\set coord '''00000000-0000-0000-0000-0000000000c1'''
\set adh '''00000000-0000-0000-0000-0000000000c2'''

SELECT pg_temp.en('service_role', NULL, $q$SELECT public.importer_pilote('pilote-ter', '{
  "projet": {"ref": "pilote-ter", "nature": "projet", "titre": "Pilote (territoires)", "sensibilite": "semi_sensible", "proprietaire": "pa"},
  "taches": []}')::text$q$) IS NOT NULL AS _ \gset
SELECT set_config('t.p', (SELECT id::text FROM projets WHERE ref_externe = 'pilote-ter' AND parent_id IS NULL), false) IS NOT NULL AS _ \gset
SELECT set_config('tt.import', 'oui', false) IS NOT NULL AS _ \gset
INSERT INTO projets (id, nature, titre, sensibilite, etape, parent_id, source_pilote, ref_externe, territoire) VALUES
  ('99999999-0000-0000-0000-000000000001', 'mission', 'La Briktrie · collecte (Ottignies)', 'semi_sensible', 'deploiement',
   current_setting('t.p')::uuid, 'pilote-ter', 'm-t1', 'Ottignies');
SELECT set_config('tt.import', '', false) IS NOT NULL AS _ \gset
SELECT pg_temp.en('authenticated', :coord, 'SELECT public.identites_a_rapprocher()::text') IS NOT NULL AS _ \gset

SELECT pg_temp.ok('la commune entre comme lieu', (SELECT type_entite FROM alias_entites WHERE cle = 'ottignies'), 'lieu');
SELECT pg_temp.ok('une adhérente ne nomme pas de lieu', pg_temp.en('authenticated', :adh,
  $q$SELECT public.citer_lieu('99999999-0000-0000-0000-000000000001', 'La Briktrie')$q$), 'refusé');
SELECT pg_temp.ok('nom trop court refusé', pg_temp.en('authenticated', :coord,
  $q$SELECT public.citer_lieu('99999999-0000-0000-0000-000000000001', 'L')$q$), 'refusé');
SELECT pg_temp.ok('la coordination nomme le vrai lieu', pg_temp.en('authenticated', :coord,
  $q$SELECT public.citer_lieu('99999999-0000-0000-0000-000000000001', '  La   Briktrie ')$q$), 'la briktrie');
SELECT pg_temp.ok('le lieu nommé devient un nom à relier', (SELECT type_entite || ':' || statut || ':' || (occurrences->0->>'role')
  FROM alias_entites WHERE cle = 'la briktrie'), 'lieu:a_valider:lieu_titre');
SELECT pg_temp.ok('relier à un territoire CTG', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('ottignies', 'ctg_territoire', '1e522711-4cc3-4439-99a6-34b36206e620', 'Ottignies-Louvain-la-Neuve')$q$), 'valide');
SELECT pg_temp.ok('le nom passe parmi les territoires', (SELECT type_entite || ':' || cible FROM alias_entites WHERE cle = 'ottignies'),
  'territoire:ctg_territoire');
SELECT pg_temp.en('authenticated', :coord, 'SELECT public.identites_a_rapprocher()::text') IS NOT NULL AS _ \gset
SELECT pg_temp.ok('recensement suivant : type gardé', (SELECT type_entite FROM alias_entites WHERE cle = 'ottignies'), 'territoire');
SELECT pg_temp.ok('le lieu relié à Space2', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('la briktrie', 'space2_lieu', '77', 'La Briktrie')$q$), 'valide');
SELECT pg_temp.ok('repères de la mission : territoire et lieu', (SELECT (r->'territoires'->0->>'nom') || ' / ' || (r->'lieux'->0->>'nom')
  FROM (SELECT public.reperes_projet('99999999-0000-0000-0000-000000000001') AS r) x), 'Ottignies-Louvain-la-Neuve / La Briktrie');
SELECT pg_temp.ok('repères fermés aux membres', pg_temp.en('authenticated', :coord,
  $q$SELECT public.reperes_projet('99999999-0000-0000-0000-000000000001')::text$q$), 'refusé');
SELECT pg_temp.ok('territoire remis à valider garde son type', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('ottignies', NULL, NULL, NULL)$q$) || ':' || (SELECT type_entite FROM alias_entites WHERE cle = 'ottignies'),
  'a_valider:territoire');
SELECT pg_temp.ok('cible inconnue refusée', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('ottignies', 'ctg_inconnu', 'x', NULL)$q$), 'refusé');
-- Retirer un lieu nommé par erreur (jamais tranché) : il disparaît de la liste.
SELECT pg_temp.en('authenticated', :coord, $q$SELECT public.citer_lieu('99999999-0000-0000-0000-000000000001', 'Briktrie erreur')$q$) IS NOT NULL AS _ \gset
SELECT pg_temp.ok('lieu retiré', pg_temp.en('authenticated', :coord,
  $q$SELECT public.citer_lieu('99999999-0000-0000-0000-000000000001', 'Briktrie erreur', true)$q$), 'briktrie erreur');
SELECT pg_temp.ok('… et disparu de la liste', (SELECT count(*)::text FROM alias_entites WHERE cle = 'briktrie erreur'), '0');
SELECT pg_temp.ok('lieux_cites fermée', pg_temp.en('authenticated', :coord, 'SELECT count(*)::text FROM lieux_cites'), 'refusé');
-- Noms cités par un projet, pour la fiche (coordination seule).
SELECT pg_temp.ok('noms du projet : refusé aux membres', pg_temp.en('authenticated', :adh,
  $q$SELECT public.noms_du_projet('99999999-0000-0000-0000-000000000001')::text$q$), 'refusé');
SELECT pg_temp.ok('noms du projet : commune et lieu du titre', pg_temp.en('authenticated', :coord,
  $q$SELECT string_agg((x->>'libelle') || ':' || (x->>'type_entite') || ':' || (x->'roles'->>0), ' / ' ORDER BY x->>'libelle')
     FROM jsonb_array_elements(public.noms_du_projet('99999999-0000-0000-0000-000000000001')) x$q$),
  'La Briktrie:lieu:lieu_titre / Ottignies:territoire:lieu_concerne');
