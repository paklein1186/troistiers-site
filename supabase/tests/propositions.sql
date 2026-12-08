-- Propositions des membres : elles entrent dans la salle d'attente, la coordination décide.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a3', 'obs@ex.org', 'Observateur', 'observateur', NULL);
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
\set obs '''00000000-0000-0000-0000-0000000000a3'''
CREATE TEMP TABLE n (k text, v text); GRANT ALL ON n TO PUBLIC;
SET ROLE service_role;
SELECT pg_temp.ok('observateur : ne propose pas', pg_temp.essai(format('SELECT public.proposer_champ(%L, NULL, NULL, NULL, %L)', 'Une idée', :obs)), 'refusé');
SELECT pg_temp.ok('titre trop court refusé', pg_temp.essai(format('SELECT public.proposer_champ(%L, NULL, NULL, NULL, %L)', 'X', :adh)), 'refusé');
SELECT pg_temp.ok('type hors handbook refusé', pg_temp.essai(format('SELECT public.proposer_champ(%L, %L, NULL, NULL, %L)', 'Une idée', 'idee', :adh)), 'refusé');
INSERT INTO n SELECT 'p', public.proposer_champ('Fresque participative à Ciney', 'piste', 'Avec les habitants.', 'Ciney', :adh)::text;
INSERT INTO n SELECT 'q', public.proposer_champ('Café réparation', NULL, NULL, NULL, :adh)::text;
SELECT pg_temp.ok('la proposition est dans la salle, signée',
  (SELECT c ->> 'auteur' || ' · ' || (c -> 'proposition' ->> 'type') || ' · ' || (c -> 'proposition' ->> 'territoire')
   FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'id' = (SELECT v FROM n WHERE k = 'p')),
  'Adhérente · piste · Ciney');
SELECT pg_temp.ok('elle suit ses propositions', (SELECT string_agg(x ->> 'statut', ',' ORDER BY x ->> 'titre') FROM jsonb_array_elements(public.mes_propositions(:adh)) x), 'en_attente,en_attente');
SELECT pg_temp.ok('personne d''autre ne les voit', jsonb_array_length(public.mes_propositions(:obs))::text, '0');
INSERT INTO n SELECT 'projet', public.qualifier_champ((SELECT v FROM n WHERE k = 'p')::uuid, NULL, NULL, NULL, :coord)::text;
SELECT public.traiter_signal((SELECT v FROM n WHERE k = 'q')::uuid, NULL, :coord);
SELECT pg_temp.ok('devenue projet ; l''autre écartée',
  (SELECT string_agg(x ->> 'statut' || ':' || (x ->> 'devenue_projet'), ',' ORDER BY x ->> 'titre') FROM jsonb_array_elements(public.mes_propositions(:adh)) x),
  'ecarte:false,rattache:true');
RESET ROLE;
SELECT pg_temp.ok('projet issu d''une proposition : type proposé, autrice partie prenante',
  (SELECT c.type || ' · ' || m.role FROM chantiers c JOIN chantier_membres m ON m.chantier_id = c.id
   WHERE c.id = (SELECT v FROM n WHERE k = 'projet')::uuid AND m.personne_id = :adh), 'piste · partie_prenante');
