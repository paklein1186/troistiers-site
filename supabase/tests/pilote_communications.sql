-- Contrat 1.2 : communications, opportunités, fiches de capitalisation.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adhérente', 'citoyen', NULL);
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
RESET ROLE;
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
CREATE FUNCTION pg_temp.titres(j jsonb) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(x ->> 'titre', ', ' ORDER BY x ->> 'titre'), '-') FROM jsonb_array_elements(j) x $$;
CREATE FUNCTION pg_temp.export(coms jsonb, opps jsonb DEFAULT '[]', fiches jsonb DEFAULT '[]') RETURNS jsonb LANGUAGE sql AS $$
  SELECT jsonb_build_object('schema_version', '1.2', 'tasks', '[]'::jsonb, 'missions', '[]'::jsonb,
    'communications', coms, 'opportunites', opps, 'fiches', fiches) $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

SELECT pg_temp.ok('import réservé à la coordination', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.importer_pilote_com('pilote-33', pg_temp.export('[]'))::text$q$), 'refusé');
SELECT pg_temp.ok('import par le serveur', pg_temp.en('service_role', NULL, $q$SELECT public.importer_pilote_com('pilote-33', pg_temp.export(
  '[{"id":"cp-1","maj_le":"2026-11-20T10:00:00Z","titre":"Portes ouvertes à Ciney","statut":"published","diffusion":"public","publie_le":"2026-11-20T10:00:00Z","texte":"Venez !","lien":"https://ex.org/po","visuel_url":"http://pas-https.org/x.png","liens":[{"url":"javascript:alert(1)","label":"x"},{"url":"https://ex.org/a","label":"A"}]},
    {"id":"cp-2","maj_le":"2026-11-21T10:00:00Z","titre":"Message aux membres","statut":"published","diffusion":"whatsapp","publie_le":"2026-11-21T10:00:00Z"},
    {"id":"cp-3","maj_le":"2026-11-22T10:00:00Z","titre":"Réservé aux membres","statut":"validated","diffusion":"public","publics":["Membres de Trois-Tiers"],"date":"2026-11-22"},
    {"id":"cp-4","maj_le":"2026-11-22T10:00:00Z","titre":"Interne","statut":"published","diffusion":"interne"},
    {"id":"cp-5","maj_le":"2026-11-22T10:00:00Z","titre":"Sensible","statut":"published","diffusion":"public","sensible":true},
    {"id":"cp-6","maj_le":"2026-11-22T10:00:00Z","titre":"Brouillon","statut":"draft","diffusion":"public"},
    {"id":"cp-7","maj_le":"2026-11-22T10:00:00Z","titre":"Programmé plus tard","statut":"scheduled","diffusion":"public","date":"2099-01-01"}]',
  '[{"id":"op-1","maj_le":"2026-11-20T10:00:00Z","nom":"Appel Wallonie rurale","type":"appel","statut":"new","echeance":"2099-02-01","url":"https://ex.org/appel"},
    {"id":"op-2","maj_le":"2026-11-20T10:00:00Z","nom":"Contact à approcher","type":"contact","statut":"new"},
    {"id":"op-3","maj_le":"2026-11-20T10:00:00Z","nom":"Appel clos","type":"appel","statut":"done"},
    {"id":"op-4","maj_le":"2026-11-20T10:00:00Z","nom":"Appel échu","type":"appel","statut":"kept","echeance":"2020-01-01"}]',
  '[{"id":"arc-1","maj_le":"2026-11-20T10:00:00Z","titre":"Fiche jachère","lien":"https://ex.org/fiche"}]'))::text$q$),
  '{"fiches": 1, "retirees": 0, "opportunites": 3, "communications": 4, "communications_non_publiables": 3}');
SELECT pg_temp.ok('public : seulement la communication publique publiée', pg_temp.en('anon', NULL,
  $q$SELECT pg_temp.titres(public.communications_visibles())$q$), 'Portes ouvertes à Ciney');
SELECT pg_temp.ok('adhérente : aussi les messages aux membres', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT pg_temp.titres(public.communications_visibles())$q$), 'Message aux membres, Portes ouvertes à Ciney, Réservé aux membres');
SELECT pg_temp.ok('liens nettoyés (javascript et visuel non https retirés)', pg_temp.en('anon', NULL,
  $q$SELECT (x -> 'liens')::text || ' ' || COALESCE(x ->> 'visuel_url', 'sans visuel') FROM jsonb_array_elements(public.communications_visibles()) x$q$),
  '[{"url": "https://ex.org/a", "label": "A"}] sans visuel');
SELECT pg_temp.ok('opportunités : le public n''a que le nombre', pg_temp.en('anon', NULL,
  $q$SELECT (o ->> 'acces') || ' ' || (o ->> 'ouvertes') || ' ' || jsonb_array_length(o -> 'liste') FROM public.opportunites_visibles() o$q$), 'false 1 0');
SELECT pg_temp.ok('opportunités : l''adhérente voit l''appel ouvert', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT string_agg(x ->> 'nom', ',') FROM jsonb_array_elements(public.opportunites_visibles() -> 'liste') x$q$), 'Appel Wallonie rurale');
SELECT pg_temp.ok('fiches : publiques', pg_temp.en('anon', NULL, $q$SELECT pg_temp.titres(public.fiches_capitalisation())$q$), 'Fiche jachère');
SELECT pg_temp.ok('lecture directe des tables : rien', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT (SELECT count(*) FROM pilote_communications) + (SELECT count(*) FROM pilote_opportunites)$q$), '0');
SELECT pg_temp.ok('devenue interne : retirée ; version plus ancienne : ignorée', pg_temp.en('service_role', NULL, $q$SELECT public.importer_pilote_com('pilote-33', pg_temp.export(
  '[{"id":"cp-1","maj_le":"2026-11-25T10:00:00Z","titre":"Portes ouvertes","statut":"published","diffusion":"interne"},
    {"id":"cp-2","maj_le":"2026-11-01T10:00:00Z","titre":"Ancienne version","statut":"published","diffusion":"whatsapp"}]'))::text$q$),
  '{"fiches": 0, "retirees": 1, "opportunites": 0, "communications": 0, "communications_non_publiables": 1}');
SELECT pg_temp.ok('titre de la version récente gardé', (SELECT titre FROM pilote_communications WHERE ref = 'cp-2'), 'Message aux membres');
SELECT pg_temp.ok('absente de l''export : jamais supprimée', (SELECT count(*)::text FROM pilote_communications WHERE ref = 'cp-3'), '1');
SELECT pg_temp.ok('suppression signalée', pg_temp.en('service_role', NULL, $q$SELECT public.importer_pilote_com('pilote-33', pg_temp.export('[]',
  '[{"id":"op-1","maj_le":"2026-11-26T10:00:00Z","supprime":true}]'))::text$q$),
  '{"fiches": 0, "retirees": 1, "opportunites": 0, "communications": 0, "communications_non_publiables": 0}');
SELECT pg_temp.ok('version 2 refusée', pg_temp.en('service_role', NULL,
  $q$SELECT public.importer_pilote_com('pilote-33', '{"schema_version":"2.0"}')::text$q$), 'refusé');

SELECT pg_temp.ok('clés 1.2 connues de l''import principal', ((public.pilote_champs_v1() -> 'racine') @> '["communications","opportunites","fiches"]')::text, 'true');
