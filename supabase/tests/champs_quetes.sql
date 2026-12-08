-- Champs, suite : quêtes nées sur ChangeTheGame dans la salle d'attente, et projets créés à la main.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'observateur', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
-- Une quête déjà reliée à un ancien projet de la base : elle n'entre pas.
INSERT INTO projets (id, nature, titre, ctg_quete_id) VALUES ('00000000-0000-0000-0000-00000000b001', 'projet', 'Ancien', '00000000-0000-0000-0000-0000000000e3');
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
\set quetes '''[{"id": "00000000-0000-0000-0000-0000000000e1", "titre": "Fresque à Ciney", "description": "Une fresque avec les habitants.", "url": "https://changethegame.xyz/quests/e1", "nature": "PROJECT", "statut": "OPEN"}, {"id": "00000000-0000-0000-0000-0000000000e2", "titre": "Jardin partagé", "brouillon": true, "url": "javascript:alert(1)"}, {"id": "00000000-0000-0000-0000-0000000000e3", "titre": "Déjà reliée"}, {"id": "pas-un-uuid", "titre": "?"}]'''
CREATE TEMP TABLE n (k text, v text); GRANT ALL ON n TO PUBLIC;

SET ROLE service_role;
SELECT pg_temp.ok('adhérente : ne capte pas', pg_temp.essai(format('SELECT public.capter_quetes_ctg(%L, %L)', :quetes, :adh)), 'refusé');
SELECT pg_temp.ok('deux quêtes entrent (déjà reliée et identifiant invalide ignorés)', public.capter_quetes_ctg(:quetes, :coord)::text, '2');
SELECT pg_temp.ok('relecture : rien de neuf', public.capter_quetes_ctg(:quetes, :coord)::text, '0');
INSERT INTO n SELECT 'e1', c ->> 'id' FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'origine_id' = '00000000-0000-0000-0000-0000000000e1';
INSERT INTO n SELECT 'e2', c ->> 'id' FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'origine_id' = '00000000-0000-0000-0000-0000000000e2';
SELECT pg_temp.ok('le champ garde la quête, la description et un lien https seulement',
  (SELECT (c -> 'proposition' ->> 'ctg_quest_id') || ' ' || (c ->> 'contenu') || ' ' || COALESCE(c ->> 'lien', '-')
   FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'id' = (SELECT v FROM n WHERE k = 'e1')),
  '00000000-0000-0000-0000-0000000000e1 Une fresque avec les habitants. https://changethegame.xyz/quests/e1');
SELECT pg_temp.ok('lien non https écarté',
  (SELECT COALESCE(c ->> 'lien', '-') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'id' = (SELECT v FROM n WHERE k = 'e2')), '-');
INSERT INTO n SELECT 'p1', public.qualifier_champ((SELECT v FROM n WHERE k = 'e1')::uuid, NULL, 'gt', NULL, :coord)::text;
RESET ROLE;
SELECT pg_temp.ok('projet issu d''une quête : relié à la quête, provenance ctg',
  (SELECT provenance || ' ' || ctg_quest_id::text || ' ' || niveau_affichage FROM chantiers WHERE id = (SELECT v FROM n WHERE k = 'p1')::uuid),
  'ctg 00000000-0000-0000-0000-0000000000e1 parties_prenantes');
SET ROLE service_role;
SELECT pg_temp.ok('une quête reliée ne revient pas', public.capter_quetes_ctg(:quetes, :coord)::text, '0');
-- Projet à la main.
SELECT pg_temp.ok('adhérente : ne crée pas de projet à la main',
  pg_temp.essai(format('SELECT public.creer_projet_manuel(%L, %L, %L, NULL, %L)', 'X', 'gt', 'membres', :adh)), 'refusé');
SELECT pg_temp.ok('titre vide refusé', pg_temp.essai(format('SELECT public.creer_projet_manuel(%L, NULL, NULL, NULL, %L)', '  ', :coord)), 'refusé');
INSERT INTO n SELECT 'm1', public.creer_projet_manuel('Université d''été', 'mission_interne', 'membres', 'Trois jours en août.', :coord)::text;
RESET ROLE;
SELECT pg_temp.ok('projet à la main : qualifié, manuel, sans quête',
  (SELECT statut || ' ' || provenance || ' ' || niveau_affichage || ' ' || (ctg_quest_id IS NULL)::text || ' ' || synthese
   FROM chantiers WHERE id = (SELECT v FROM n WHERE k = 'm1')::uuid), 'qualifie manuel membres true Trois jours en août.');
SET ROLE service_role;
-- Rattacher une quête à un projet sans quête : il la prend.
SELECT public.rattacher_champ((SELECT v FROM n WHERE k = 'e2')::uuid, (SELECT v FROM n WHERE k = 'm1')::uuid, :coord);
RESET ROLE;
SELECT pg_temp.ok('rattacher une quête : le projet prend la quête',
  (SELECT ctg_quest_id::text FROM chantiers WHERE id = (SELECT v FROM n WHERE k = 'm1')::uuid), '00000000-0000-0000-0000-0000000000e2');
-- Une autre quête vers un projet qui en a déjà une : refus.
SET ROLE service_role;
SELECT public.capter_quetes_ctg('[{"id": "00000000-0000-0000-0000-0000000000e4", "titre": "Autre"}]', :coord);
SELECT pg_temp.ok('un projet, une quête',
  pg_temp.essai(format('SELECT public.rattacher_champ(%L, %L, %L)',
    (SELECT s.id FROM signaux s WHERE s.origine_id = '00000000-0000-0000-0000-0000000000e4'), (SELECT v FROM n WHERE k = 'm1'), :coord)), 'refusé');
RESET ROLE;

-- Fusionner une mission du Pilote dans un projet qui n'a pas de mission : elle devient sa mission.
INSERT INTO projets (id, nature, titre, source_pilote, ref_externe) VALUES ('00000000-0000-0000-0000-00000000b002', 'mission', 'Mission X', 'pilote-z', 'pilote-z:mission:x');
INSERT INTO signaux (source, titre, provenance, origine_id, proposition) VALUES ('import', 'Mission X', 'pilote', 'pilote-z:mission:x', '{"projet_id": "00000000-0000-0000-0000-00000000b002"}');
SET ROLE service_role;
SELECT public.rattacher_champ((SELECT id FROM signaux WHERE origine_id = 'pilote-z:mission:x'), (SELECT v FROM n WHERE k = 'm1')::uuid, :coord);
RESET ROLE;
SELECT pg_temp.ok('fusionner une mission : le projet la prend', (SELECT projet_id::text FROM chantiers WHERE id = (SELECT v FROM n WHERE k = 'm1')::uuid), '00000000-0000-0000-0000-00000000b002');
