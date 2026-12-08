-- Salle d'attente des Champs : missions du Pilote captées comme champs, qualifiées en projets, rattachées ou écartées.
-- Jeu : tests/fixtures/pilote-v1-1-exemple.json (données fictives).
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set export `cat tests/fixtures/pilote-v1-1-exemple.json`
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'eq@ex.org', 'Adhérente', 'adherent', NULL);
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
\set eq '''00000000-0000-0000-0000-0000000000a2'''
CREATE TEMP TABLE n (k text, v text); GRANT ALL ON n TO PUBLIC;
INSERT INTO n SELECT 'missions', count(*)::text FROM projets WHERE source_pilote = 'pilote-x' AND parent_id IS NOT NULL;

SET ROLE service_role;
SELECT pg_temp.ok('adhérente sans badge Coordination : salle fermée', pg_temp.essai(format('SELECT public.salle_champs(%L)', :eq)), 'refusé');
SELECT pg_temp.ok('compteur avant captation = nombre de missions',
  public.nb_champs(:coord)::text, (SELECT v FROM n WHERE k = 'missions'));
SELECT pg_temp.ok('captation : une mission = un champ', public.capter_missions_pilote(:coord)::text, (SELECT v FROM n WHERE k = 'missions'));
SELECT pg_temp.ok('captation répétée : rien de neuf', public.capter_missions_pilote(:coord)::text, '0');
SELECT pg_temp.ok('compteur inchangé après captation', public.nb_champs(:coord)::text, (SELECT v FROM n WHERE k = 'missions'));
SELECT public.deposer_signal('compte_rendu', 'Compte rendu : idée de fresque', 'Une fresque à Ciney ?', NULL, NULL, 0.4, NULL, 'pilote-cr', 'cr-1') IS NOT NULL;
SELECT pg_temp.ok('un compte rendu du Pilote arrive aussi dans la salle', public.nb_champs(:coord)::text, ((SELECT v FROM n WHERE k = 'missions')::int + 1)::text);
SELECT pg_temp.ok('chaque mission captée porte sa mission et un niveau proposé',
  (SELECT bool_and((c -> 'proposition' ->> 'projet_id') IS NOT NULL AND (c -> 'proposition' ->> 'niveau') IN ('sensible', 'parties_prenantes')
                   AND (c ->> 'mission_existe')::boolean)::text
   FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote'), 'true');
-- a : une mission (devient un projet) ; b : le compte rendu (rattaché au projet) ; c : l'autre mission (écartée).
INSERT INTO n SELECT 'a', (c ->> 'id') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote' ORDER BY c ->> 'titre' LIMIT 1;
INSERT INTO n SELECT 'b', (c ->> 'id') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote-cr';
INSERT INTO n SELECT 'c', (c ->> 'id') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote' ORDER BY c ->> 'titre' OFFSET 1 LIMIT 1;
SELECT pg_temp.ok('adhérente ne qualifie pas', pg_temp.essai(format('SELECT public.qualifier_champ(%L, NULL, NULL, NULL, %L)', (SELECT v FROM n WHERE k = 'a'), :eq)), 'refusé');
INSERT INTO n SELECT 'projet', public.qualifier_champ((SELECT v FROM n WHERE k = 'a')::uuid, 'Projet de test', 'gt', 'membres', :coord)::text;
RESET ROLE;
SELECT pg_temp.ok('projet créé : qualifié, type, niveau, provenance Pilote, mission liée',
  (SELECT c.statut || ' ' || c.type || ' ' || c.niveau_affichage || ' ' || c.provenance || ' ' || (c.projet_id IS NOT NULL)::text
   FROM chantiers c WHERE c.id = (SELECT v FROM n WHERE k = 'projet')::uuid), 'qualifie gt membres pilote true');
SELECT pg_temp.ok('le champ est rattaché au projet',
  (SELECT statut || ' ' || (chantier_id::text = (SELECT v FROM n WHERE k = 'projet'))::text FROM signaux WHERE id = (SELECT v FROM n WHERE k = 'a')::uuid), 'rattache true');
SET ROLE service_role;
SELECT pg_temp.ok('un champ traité ne se qualifie pas deux fois', pg_temp.essai(format('SELECT public.qualifier_champ(%L, NULL, NULL, NULL, %L)', (SELECT v FROM n WHERE k = 'a'), :coord)), 'refusé');
SELECT public.traiter_signal((SELECT v FROM n WHERE k = 'b')::uuid, (SELECT v FROM n WHERE k = 'projet')::uuid, :coord);
SELECT public.traiter_signal((SELECT v FROM n WHERE k = 'c')::uuid, NULL, :coord);
SELECT pg_temp.ok('rattacher et écarter : la salle diminue de 3',
  jsonb_array_length(public.salle_champs(:coord) -> 'champs')::text, ((SELECT v FROM n WHERE k = 'missions')::int - 2)::text);
SELECT pg_temp.ok('le projet est proposé pour rattacher', (public.salle_champs(:coord) -> 'projets' -> 0 ->> 'titre'), 'Projet de test');
SELECT pg_temp.ok('nouvelle captation : ni le projet, ni l''écarté ne reviennent', public.capter_missions_pilote(:coord)::text, '0');
SELECT pg_temp.ok('écartés listés', jsonb_array_length(public.champs_ecartes(:coord))::text, '1');
SELECT public.reprendre_champ((SELECT v FROM n WHERE k = 'c')::uuid, :coord);
SELECT pg_temp.ok('reprendre un écarté : retour dans la salle',
  jsonb_array_length(public.salle_champs(:coord) -> 'champs')::text, ((SELECT v FROM n WHERE k = 'missions')::int - 1)::text);
RESET ROLE;
SELECT pg_temp.ok('type proposé d''après la famille',
  public.type_depuis_famille('gt-pistes') || ' ' || public.type_depuis_famille('gt-sdc') || ' ' || public.type_depuis_famille('socle-admin')
  || ' ' || public.type_depuis_famille('coordination-spw'), 'piste gt mission_interne mission_accompagnants');

-- Vitrine à valider : une mission n'y apparaît qu'une fois devenue projet dans la salle d'attente.
UPDATE projets SET resume_public = 'Résumé proposé.', resume_valide = false WHERE source_pilote = 'pilote-x' AND parent_id IS NOT NULL;
SET ROLE service_role;
SELECT pg_temp.ok('vitrine : seule la mission devenue projet',
  (SELECT string_agg(b ->> 'id', ',') FROM jsonb_array_elements(public.brouillons_a_valider(:coord)) b),
  (SELECT projet_id::text FROM chantiers WHERE id = (SELECT v FROM n WHERE k = 'projet')::uuid));
RESET ROLE;
