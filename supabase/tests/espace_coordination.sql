-- Espace coordination : seul le badge « Coordination » (niveau 5) l'ouvre.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'observateur', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'eq@ex.org', 'Équipe', 'equipe', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000c1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
SET ROLE service_role;
SELECT pg_temp.ok('badge Coordination : espace ouvert', public.est_coordination('00000000-0000-0000-0000-0000000000c1')::text, 'true');
SELECT pg_temp.ok('admin de la guilde sur CTG (profil équipe) : ouvert sans badge posé à la main', public.est_coordination('00000000-0000-0000-0000-0000000000c2')::text, 'true');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'eq@ex.org', 'Équipe', 'adherent', NULL);
SELECT pg_temp.ok('n''est plus admin sur CTG : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000c2')::text, 'false');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'eq@ex.org', 'Équipe', 'equipe', NULL);
SELECT pg_temp.ok('redevient admin : rouvert', public.est_coordination('00000000-0000-0000-0000-0000000000c2')::text, 'true');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'observateur', NULL);
SELECT pg_temp.ok('badge posé à la main : gardé même sans être admin sur CTG', public.est_coordination('00000000-0000-0000-0000-0000000000c1')::text, 'true');

SELECT pg_temp.ok('inconnu : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000ff')::text, 'false');
RESET ROLE;
UPDATE badge_attributions SET fin = now() - interval '1 day' WHERE personne_id = '00000000-0000-0000-0000-0000000000c1' AND badge_code = 'coordination';
SET ROLE service_role;
SELECT pg_temp.ok('badge échu : fermé', public.est_coordination('00000000-0000-0000-0000-0000000000c1')::text, 'false');
RESET ROLE;
