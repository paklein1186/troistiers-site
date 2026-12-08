-- Perméabilité, étape 4 : classe des projets, résumé d'une quête par niveau, « Mes quêtes ».
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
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
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
CREATE FUNCTION pg_temp.c(p_id text) RETURNS jsonb LANGUAGE sql AS $$ SELECT public.contenu_ctg(p_id::uuid) $$;
CREATE FUNCTION pg_temp.integrer(p_projet text, p_quete text, p jsonb) RETURNS text LANGUAGE plpgsql AS $$
BEGIN
  SET LOCAL ROLE service_role;
  RETURN public.integrer_retours_ctg(p_projet::uuid, p_quete::uuid, p)::text;
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coord', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adh', 'adherent', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;

SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c3', 'contrib@ex.org', 'Contrib', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000d4', 'autre@ex.org', 'Autre', 'adherent', NULL);
RESET ROLE;
INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, ctg_quete_id, ctg_publie_le) VALUES
  ('66666666-0000-0000-0000-000000000001', 'mission', 'Journée', 'transparent', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000001', now()),
  ('66666666-0000-0000-0000-000000000005', 'projet', 'Sans quête', 'transparent', 'deploiement', 'R', true, NULL, NULL);
INSERT INTO taches (id, projet_id, titre, provenance, statut) VALUES
  ('77777777-0000-0000-0000-000000000001', '66666666-0000-0000-0000-000000000001', 'Atelier', 'site', 'a_faire');
SET ROLE service_role;
SELECT public.regler_registre('66666666-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'suivi', NULL, 'site', '00000000-0000-0000-0000-0000000000a1');
SELECT public.regler_registre('66666666-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000c3', 'contributeur', NULL, 'site', '00000000-0000-0000-0000-0000000000a1');
RESET ROLE;
SELECT pg_temp.integrer('66666666-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', jsonb_build_object(
  'nouvelles', jsonb_build_array(jsonb_build_object('id', 'n1', 'titre', 'Lancement', 'niveau', 'suivi', 'publiee_le', now() - interval '1 day')),
  'decisions', jsonb_build_array(jsonb_build_object('id', 'd1', 'question', 'Date ?', 'niveau', 'contributeur', 'creee_le', now() - interval '2 days')),
  'messages', jsonb_build_array(jsonb_build_object('id', 'm1', 'extrait', 'Entre nous', 'niveau', 'lead', 'ecrit_le', now() - interval '1 day'),
                                jsonb_build_object('id', 'm0', 'extrait', 'Ancien', 'niveau', 'suivi', 'ecrit_le', now() - interval '20 days')),
  'heures', jsonb_build_array(jsonb_build_object('id', 'h1', 'tache', '77777777-0000-0000-0000-000000000001', 'heures', 3))));
CREATE FUNCTION pg_temp.r(p_uid text, p_jours int DEFAULT 7) RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN SET LOCAL ROLE service_role; RETURN public.resume_quete('66666666-0000-0000-0000-000000000001', p_uid::uuid, p_jours); END $$;
CREATE FUNCTION pg_temp.types(j jsonb) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(e ->> 'type', ',' ORDER BY e ->> 'type'), '∅') FROM jsonb_array_elements(j -> 'evenements') e $$;
SELECT pg_temp.ok('suivi : la nouvelle seulement, pas d''heures', pg_temp.types(pg_temp.r('00000000-0000-0000-0000-0000000000b2')) || ' ' || COALESCE(pg_temp.r('00000000-0000-0000-0000-0000000000b2') ->> 'heures', '∅'), 'nouvelle ∅');
SELECT pg_temp.ok('contributeur : aussi la décision, et les heures', pg_temp.types(pg_temp.r('00000000-0000-0000-0000-0000000000c3')) || ' ' || (pg_temp.r('00000000-0000-0000-0000-0000000000c3') ->> 'heures'), 'decision,nouvelle 3.00');
SELECT pg_temp.ok('coordination : tout, sur 7 jours', pg_temp.types(pg_temp.r('00000000-0000-0000-0000-0000000000a1')), 'decision,message,nouvelle');
SELECT pg_temp.ok('sur 30 jours : aussi l''ancien message', pg_temp.types(pg_temp.r('00000000-0000-0000-0000-0000000000a1', 30)), 'decision,message,message,nouvelle');
SELECT pg_temp.ok('hors registre : rien', COALESCE(pg_temp.r('00000000-0000-0000-0000-0000000000d4')::text, '∅'), '∅');
SELECT pg_temp.ok('résumé fermé au navigateur', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.resume_quete('66666666-0000-0000-0000-000000000001', NULL)::text$q$), 'refusé');
SELECT pg_temp.ok('mes quêtes (suivi) : niveau et nouveautés visibles', pg_temp.en('service_role', NULL,
  $q$SELECT string_agg((q ->> 'titre') || ':' || (q ->> 'niveau') || ':' || (q ->> 'nouveautes'), ',') FROM jsonb_array_elements(public.mes_quetes('00000000-0000-0000-0000-0000000000b2')) q$q$),
  'Journée:suivi:1');
SELECT pg_temp.ok('mes quêtes : rien hors registre', pg_temp.en('service_role', NULL, $q$SELECT public.mes_quetes('00000000-0000-0000-0000-0000000000d4')::text$q$), '[]');
SELECT pg_temp.ok('liste des projets : classe de quête', pg_temp.en('service_role', NULL,
  $q$SELECT string_agg((v ->> 'titre') || ':' || COALESCE(v -> 'classe' ->> 'code', '∅'), ',' ORDER BY v ->> 'titre') FROM jsonb_array_elements(public.projets_visibles('00000000-0000-0000-0000-0000000000a1')) v$q$),
  'Journée:mission,Sans quête:structurant');
