-- Chantiers, étape 1 du pont : rapprochement des identités (personnes du Pilote ↔ comptes CTG, lieux ↔ fiches).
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

-- Un Pilote importé : « pa » (connu), « eve » et « col » pas encore reliés.
SELECT pg_temp.en('service_role', NULL, $q$SELECT public.importer_pilote('pilote-id', '{
  "projet": {"ref": "pilote-id", "nature": "projet", "titre": "Pivot (identités)", "sensibilite": "sensible", "proprietaire": "pa"},
  "taches": [
    {"ref": "t1", "couloir": "Pilotage", "titre": "Budget", "debut": "2026-09-01", "fin": "2026-11-30", "statut": "en_cours",
     "responsables": ["pa", "eve"], "sous_taches": []},
    {"ref": "t2", "couloir": "Communauté", "titre": "Site", "debut": "2026-10-01", "fin": "2026-12-31", "statut": "a_faire",
     "responsables": ["col"], "sous_taches": []}
  ]}')::text$q$) IS NOT NULL AS _ \gset
UPDATE alias_personnes SET personne_id = '00000000-0000-0000-0000-0000000000a1' WHERE source = 'pilote-id' AND alias = 'pa';
UPDATE alias_personnes SET statut = 'valide' WHERE source = 'pilote-id' AND alias = 'pa';
UPDATE alias_personnes SET libelle = 'Eve' WHERE source = 'pilote-id' AND alias = 'eve';
SELECT set_config('t.p', (SELECT id::text FROM projets WHERE ref_externe = 'pilote-id' AND parent_id IS NULL), false) IS NOT NULL AS _ \gset

-- Deux missions du Pilote qui citent le même lieu (écrit autrement), et une entité « sans fiche ».
SELECT set_config('tt.import', 'oui', false) IS NOT NULL AS _ \gset
INSERT INTO projets (id, nature, titre, sensibilite, etape, parent_id, source_pilote, ref_externe, territoire) VALUES
  ('88888888-0000-0000-0000-000000000001', 'mission', 'Mission A', 'semi_sensible', 'deploiement', current_setting('t.p')::uuid, 'pilote-id', 'm-a', 'La Louvière'),
  ('88888888-0000-0000-0000-000000000002', 'mission', 'Mission B', 'semi_sensible', 'deploiement', current_setting('t.p')::uuid, 'pilote-id', 'm-b', '  la   louvière ');
INSERT INTO projet_entites (projet_id, entite_ctg, entite_nom, role) VALUES
  ('88888888-0000-0000-0000-000000000001', 'AUTRE', 'GAL Pays de l''Ourthe', 'financeur'),
  ('88888888-0000-0000-0000-000000000002', 'AUTRE', 'GAL pays de l''Ourthe', 'financeur');
SELECT set_config('tt.import', '', false) IS NOT NULL AS _ \gset

-- Accès : coordination seule.
SELECT pg_temp.ok('une adhérente ne voit pas les identités',
  pg_temp.en('authenticated', :adh, 'SELECT public.identites_a_rapprocher()::text'), 'refusé');
SELECT pg_temp.ok('table alias_entites fermée', pg_temp.en('authenticated', :coord, 'SELECT count(*)::text FROM alias_entites'), 'refusé');
SELECT set_config('t.id', pg_temp.en('authenticated', :coord, 'SELECT public.identites_a_rapprocher()::text'), false) IS NOT NULL AS _ \gset
SELECT pg_temp.ok('codes à valider en tête, avec leurs tâches',
  (SELECT string_agg(x->>'alias' || ':' || (x->>'statut') || ':' || (x->>'taches'), ',' ORDER BY o)
   FROM jsonb_array_elements(current_setting('t.id')::jsonb->'personnes') WITH ORDINALITY AS t(x, o) WHERE x->>'source' = 'pilote-id'),
  'col:a_valider:1,eve:a_valider:1,pa:valide:1');
SELECT pg_temp.ok('lieu recensé une fois malgré l''écriture différente, deux missions',
  (SELECT jsonb_array_length(x->'occurrences')::text || ':' || (x->>'type_entite')
   FROM jsonb_array_elements(current_setting('t.id')::jsonb->'entites') x WHERE x->>'cle' = 'la louvière'), '2:lieu');
SELECT pg_temp.ok('organisation recensée (financeur)',
  (SELECT x->>'type_entite' FROM jsonb_array_elements(current_setting('t.id')::jsonb->'entites') x WHERE x->>'cle' = 'gal pays de l''ourthe'), 'organisation');
SELECT pg_temp.ok('personnes connues proposées comme candidats',
  (SELECT count(*)::text FROM jsonb_array_elements(current_setting('t.id')::jsonb->'connues') x WHERE x->>'nom' = 'Pierre-Alexandre Test'), '1');

-- Proposer des candidats : jamais sur une ligne déjà tranchée.
SELECT pg_temp.ok('candidats enregistrés (à valider seulement)', pg_temp.en('authenticated', :coord, $q$SELECT public.proposer_identites(
  '[{"source":"pilote-id","alias":"eve","candidats":[{"id":"00000000-0000-0000-0000-0000000000e1","nom":"Eve Test","score":0.7}]},
    {"source":"pilote-id","alias":"pa","candidats":[{"id":"x","nom":"Autre","score":0.3}]}]',
  '[{"cle":"la louvière","candidats":[{"cible":"ctg_guild","id":"g1","nom":"La Louvière","score":1}]}]')::text$q$),
  '{"entites": 1, "personnes": 1}');
SELECT pg_temp.ok('ligne tranchée intacte', (SELECT candidats::text FROM alias_personnes WHERE source = 'pilote-id' AND alias = 'pa'), '[]');

-- Trancher : refusé hors coordination.
SELECT pg_temp.ok('une adhérente ne tranche pas', pg_temp.en('authenticated', :adh,
  $q$SELECT public.trancher_identite_personne('pilote-id', 'eve', '00000000-0000-0000-0000-0000000000e1', 'Eve Test')$q$), 'refusé');

-- Compte CTG d'une personne déjà connue : le code se relie, ses tâches aussi.
SELECT pg_temp.ok('« col » → personne connue', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_personne('pilote-id', 'col', '00000000-0000-0000-0000-0000000000c2', 'Adhérente')$q$), 'valide');
SELECT pg_temp.ok('tâche de « col » reprise par la personne', (SELECT ('00000000-0000-0000-0000-0000000000c2' = ANY (responsables))::text
  || ':' || (array_length(responsables_alias, 1) IS NULL)::text FROM taches WHERE ref_externe = 't2' AND projet_id = current_setting('t.p')::uuid), 'true:true');

-- Compte CTG d'une personne jamais connectée : gardé en attente, relié tout seul à sa première connexion.
SELECT pg_temp.ok('« eve » → compte CTG pas encore connu', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_personne('pilote-id', 'eve', '00000000-0000-0000-0000-0000000000e1', 'Eve Test')$q$), 'valide');
SELECT pg_temp.ok('« eve » : identifiant CTG gardé, pas de fiche', (SELECT ctg_user_id::text || ':' || COALESCE(personne_id::text, '∅')
  FROM alias_personnes WHERE source = 'pilote-id' AND alias = 'eve'), '00000000-0000-0000-0000-0000000000e1:∅');
SELECT pg_temp.ok('le serveur lit le compte CTG du code', pg_temp.en('service_role', NULL,
  $q$SELECT public.compte_ctg_du_code('pilote-id', 'eve')::text$q$), '00000000-0000-0000-0000-0000000000e1');
SELECT pg_temp.ok('une personne ne le lit pas', pg_temp.en('authenticated', :coord,
  $q$SELECT public.compte_ctg_du_code('pilote-id', 'eve')::text$q$), 'refusé');
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000e1', 'eve@ex.org', 'Eve Test', 'observateur', NULL) IS NOT NULL AS _ \gset
RESET ROLE;
SELECT pg_temp.ok('première connexion : « eve » relié tout seul', (SELECT personne_id::text FROM alias_personnes WHERE source = 'pilote-id' AND alias = 'eve'),
  '00000000-0000-0000-0000-0000000000e1');
SELECT pg_temp.ok('… et sa tâche aussi', (SELECT ('00000000-0000-0000-0000-0000000000e1' = ANY (responsables))::text || ':' || ('eve' = ANY (responsables_alias))::text
  FROM taches WHERE ref_externe = 't1' AND projet_id = current_setting('t.p')::uuid), 'true:false');

-- Sans compte, puis remettre à valider.
SELECT pg_temp.ok('« col » sans compte', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_personne('pilote-id', 'col', NULL, NULL, true, 'Prestataire externe')$q$), 'sans_compte');
SELECT pg_temp.ok('sans compte : motif gardé, lien retiré', (SELECT motif || ':' || COALESCE(personne_id::text, '∅') FROM alias_personnes
  WHERE source = 'pilote-id' AND alias = 'col'), 'Prestataire externe:∅');
CREATE FUNCTION pg_temp.inconnu() RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('test.uid', '00000000-0000-0000-0000-0000000000c1', true);
  PERFORM public.trancher_identite_personne('pilote-id', 'zzz', NULL, NULL);
  RETURN 'accepté';
EXCEPTION WHEN no_data_found THEN RETURN 'refusé';
END $$;
SELECT pg_temp.ok('code inconnu refusé', pg_temp.inconnu(), 'refusé');
SELECT pg_temp.ok('journal des décisions', (SELECT count(*)::text FROM journal WHERE action LIKE 'identite_personne_%' AND objet_id LIKE 'pilote-id:%'), '3');

-- Entités : une fiche CTG met à jour les liens « sans fiche » des projets.
SELECT pg_temp.ok('fiche incomplète refusée', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('gal pays de l''ourthe', 'ctg_guild', '', NULL)$q$), 'refusé');
SELECT pg_temp.ok('GAL relié à une guilde CTG', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('gal pays de l''ourthe', 'ctg_guild', 'gal-ourthe-1', 'GAL Pays de l''Ourthe')$q$), 'valide');
SELECT pg_temp.ok('liens des deux projets passés en GUILD', (SELECT string_agg(entite_ctg || ':' || entite_id, ',') FROM projet_entites
  WHERE projet_id IN ('88888888-0000-0000-0000-000000000001', '88888888-0000-0000-0000-000000000002')), 'GUILD:gal-ourthe-1,GUILD:gal-ourthe-1');
SELECT pg_temp.ok('lieu relié à Space2 (aucun lien de projet touché)', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('la louvière', 'space2_lieu', '42', 'Tiers-lieu de La Louvière')$q$), 'valide');
SELECT pg_temp.ok('recensement suivant : décision gardée', (SELECT statut || ':' || cible || ':' || cible_id FROM alias_entites WHERE cle = 'la louvière'),
  'valide:space2_lieu:42');
SELECT pg_temp.en('authenticated', :coord, 'SELECT public.identites_a_rapprocher()::text') IS NOT NULL AS _ \gset
SELECT pg_temp.ok('… même après un nouveau recensement', (SELECT statut || ':' || cible_id FROM alias_entites WHERE cle = 'la louvière'), 'valide:42');
SELECT pg_temp.ok('lieu remis à valider', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('la louvière', NULL, NULL, NULL)$q$), 'a_valider');
SELECT pg_temp.ok('sans fiche', pg_temp.en('authenticated', :coord,
  $q$SELECT public.trancher_identite_entite('la louvière', NULL, NULL, NULL, true, 'Pas encore de fiche')$q$), 'sans_fiche');
