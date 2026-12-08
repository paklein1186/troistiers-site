-- Espace coordination : seul le badge « Coordination » (niveau 5) l'ouvre.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'eq@ex.org', 'Équipe', 'equipe', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000c1', 'coordination', 'manuel');
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
SET ROLE service_role;
SELECT pg_temp.ok('badge Coordination : espace ouvert', public.est_coordination('00000000-0000-0000-0000-0000000000c1')::text, 'true');
SELECT pg_temp.ok('équipe sans badge Coordination : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000c2')::text, 'false');
SELECT pg_temp.ok('inconnu : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000ff')::text, 'false');
RESET ROLE;
UPDATE badge_attributions SET fin = now() - interval '1 day' WHERE personne_id = '00000000-0000-0000-0000-0000000000c1' AND badge_code = 'coordination';
SET ROLE service_role;
SELECT pg_temp.ok('badge échu : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000c1')::text, 'false');
RESET ROLE;
