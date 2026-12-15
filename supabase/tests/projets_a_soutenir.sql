-- Besoins des projets dans « À soutenir » (décisions de PA du 15/12 : 1B, 2A) : projets_a_soutenir().
\set QUIET 1
\pset format unaligned
\pset tuples_only on
INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, besoins_publics, ctg_quete_id) VALUES
  ('44444444-0000-0000-0000-000000000001', 'mission', 'A Transparent', 'transparent', 'deploiement', 'Résumé A', true, true, NULL),
  ('44444444-0000-0000-0000-000000000002', 'mission', 'B Semi', 'semi_sensible', 'deploiement', 'Résumé B', true, true, NULL),
  ('44444444-0000-0000-0000-000000000003', 'mission', 'C Sensible', 'sensible', 'deploiement', NULL, false, true, NULL),
  ('44444444-0000-0000-0000-000000000004', 'mission', 'D Salle', 'transparent', 'deploiement', NULL, false, true, NULL),
  ('44444444-0000-0000-0000-000000000005', 'mission', 'E Quête', 'transparent', 'deploiement', NULL, false, true, 'aaaaaaaa-0000-0000-0000-000000000005'),
  ('44444444-0000-0000-0000-000000000006', 'mission', 'F Veto', 'transparent', 'deploiement', NULL, false, true, 'aaaaaaaa-0000-0000-0000-000000000006');
INSERT INTO chantiers (titre, type, statut, projet_id) VALUES
  ('A', 'gt', 'qualifie', '44444444-0000-0000-0000-000000000001'),
  ('B', 'mission_interne', 'qualifie', '44444444-0000-0000-0000-000000000002'),
  ('C', 'gt', 'qualifie', '44444444-0000-0000-0000-000000000003'),
  ('D', 'gt', 'a_qualifier', '44444444-0000-0000-0000-000000000004'),
  ('E', 'gt', 'qualifie', '44444444-0000-0000-0000-000000000005'),
  ('F', 'gt', 'qualifie', '44444444-0000-0000-0000-000000000006');
UPDATE chantiers SET quete_veto = 'suspendue' WHERE projet_id = '44444444-0000-0000-0000-000000000006';
INSERT INTO besoins_projet (projet_id, titre, categorie, statut, public) VALUES
  ('44444444-0000-0000-0000-000000000001', 'Bénévoles', 'VOLUNTEER', 'OPEN', true),
  ('44444444-0000-0000-0000-000000000001', 'Interne', 'GENERAL', 'OPEN', false),
  ('44444444-0000-0000-0000-000000000001', 'Fini', 'GENERAL', 'MET', true),
  ('44444444-0000-0000-0000-000000000002', 'Une salle', 'PLACE', 'OPEN', true),
  ('44444444-0000-0000-0000-000000000003', 'Secret', 'GENERAL', 'OPEN', true),
  ('44444444-0000-0000-0000-000000000004', 'Pas encore', 'GENERAL', 'OPEN', true),
  ('44444444-0000-0000-0000-000000000005', 'Versé', 'GENERAL', 'OPEN', true),
  ('44444444-0000-0000-0000-000000000006', 'Suspendu', 'GENERAL', 'OPEN', true);

CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
CREATE TEMP TABLE r AS SELECT x FROM jsonb_array_elements(public.projets_a_soutenir()) x;
CREATE FUNCTION pg_temp.p(n text) RETURNS jsonb LANGUAGE sql AS $$ SELECT x FROM r WHERE x->>'id' = '44444444-0000-0000-0000-00000000000' || n $$;

SELECT pg_temp.ok('projets listés', (SELECT string_agg(right(x->>'id', 1), ',' ORDER BY x->>'id') FROM r), '1,2,5');
SELECT pg_temp.ok('transparent : titre et résumé', (SELECT (pg_temp.p('1')->>'titre') || ' / ' || (pg_temp.p('1')->>'resume')), 'A Transparent / Résumé A');
SELECT pg_temp.ok('transparent : seulement les besoins publics ouverts', (SELECT string_agg(b->>'titre', ',') FROM jsonb_array_elements(pg_temp.p('1')->'besoins') b), 'Bénévoles');
SELECT pg_temp.ok('semi-sensible en cours : besoin sans titre', COALESCE(pg_temp.p('2')->>'titre', 'anonyme') || ' / ' || (pg_temp.p('2')->'besoins'->0->>'titre') || ' / ' || (pg_temp.p('2')->>'type'), 'anonyme / Une salle / mission_interne');
SELECT pg_temp.ok('quête : identifiant, pas de besoin de la base', (pg_temp.p('5')->>'quete') || ' / ' || jsonb_array_length(pg_temp.p('5')->'besoins'), 'aaaaaaaa-0000-0000-0000-000000000005 / 0');
SET ROLE anon;
SELECT pg_temp.ok('lisible par le public', (jsonb_array_length(public.projets_a_soutenir()))::text, '3');
RESET ROLE;
