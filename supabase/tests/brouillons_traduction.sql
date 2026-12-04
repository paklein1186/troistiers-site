-- Traduction des brouillons par la tâche planifiée : clé propre, texte non validé seulement, empreinte.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
-- Appel en anon, avec une clé donnée (comme l'en-tête x-traduction-key).
CREATE FUNCTION pg_temp.anon(p_cle text, p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  SET LOCAL ROLE anon;
  PERFORM set_config('test.cle_service', COALESCE(p_cle, ''), true);
  EXECUTE p_sql INTO r;
  RESET ROLE; PERFORM set_config('test.cle_service', '', true);
  RETURN COALESCE(nullif(r, ''), '∅');
EXCEPTION WHEN insufficient_privilege OR check_violation THEN
  RESET ROLE; PERFORM set_config('test.cle_service', '', true);
  RETURN 'refusé';
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, enjeux, enjeux_valide) VALUES
  ('77777777-0000-0000-0000-000000000001', 'projet', 'Anglais', 'transparent', 'deploiement', 'Europe is dotted with gems.', false, 'Funding.', false),
  ('77777777-0000-0000-0000-000000000002', 'projet', 'Validé', 'transparent', 'deploiement', 'Déjà validé.', true, NULL, false),
  ('77777777-0000-0000-0000-000000000003', 'projet', 'Mixte', 'transparent', 'deploiement', 'Résumé validé.', true, 'Open enjeux.', false);

SELECT set_config('t.cle', public.creer_cle_service('traduction'), false) IS NOT NULL;

SELECT pg_temp.ok('sans clé : refusé', pg_temp.anon(NULL, 'SELECT public.brouillons_a_traduire()::text'), 'refusé');
SELECT pg_temp.ok('mauvaise clé : refusé', pg_temp.anon(repeat('x', 64), 'SELECT public.brouillons_a_traduire()::text'), 'refusé');
SELECT pg_temp.ok('table des clés illisible en anon', pg_temp.anon(NULL, 'SELECT count(*)::text FROM public.cles_service'), 'refusé');
SELECT pg_temp.ok('création de clé interdite en anon', pg_temp.anon(NULL, 'SELECT public.creer_cle_service(''x'')'), 'refusé');

SELECT pg_temp.ok('deux brouillons à lire (le validé non)',
  pg_temp.anon(current_setting('t.cle'), 'SELECT string_agg(x ->> ''titre'', '','' ORDER BY x ->> ''titre'') FROM jsonb_array_elements(public.brouillons_a_traduire()) x'),
  'Anglais,Mixte');
SELECT pg_temp.ok('le résumé validé n''est pas transmis',
  pg_temp.anon(current_setting('t.cle'), 'SELECT coalesce(x ->> ''resume'', ''null'') FROM jsonb_array_elements(public.brouillons_a_traduire()) x WHERE x ->> ''titre'' = ''Mixte'''),
  'null');

SELECT set_config('t.emp', public.empreinte_brouillon(p), false) IS NOT NULL FROM projets p WHERE id = '77777777-0000-0000-0000-000000000001';
SELECT pg_temp.ok('mauvaise empreinte : rien écrit',
  pg_temp.anon(current_setting('t.cle'), $$SELECT public.traduire_brouillon('77777777-0000-0000-0000-000000000001', 'x', 'FR', 'FR')$$), 'change');
SELECT pg_temp.ok('traduction écrite',
  pg_temp.anon(current_setting('t.cle'), format($$SELECT public.traduire_brouillon('77777777-0000-0000-0000-000000000001', %L, 'L''Europe regorge de joyaux.', 'Financement.')$$, current_setting('t.emp'))), 'traduit');
SELECT pg_temp.ok('reste en brouillon', (SELECT resume_public || ' / ' || resume_valide FROM projets WHERE id = '77777777-0000-0000-0000-000000000001'), 'L''Europe regorge de joyaux. / false');

SELECT set_config('t.emp3', public.empreinte_brouillon(p), false) IS NOT NULL FROM projets p WHERE id = '77777777-0000-0000-0000-000000000003';
SELECT pg_temp.ok('résumé validé ignoré',
  pg_temp.anon(current_setting('t.cle'), format($$SELECT public.traduire_brouillon('77777777-0000-0000-0000-000000000003', %L, 'Écrasé ?', NULL)$$, current_setting('t.emp3'))), 'traduit');
SELECT pg_temp.ok('le résumé validé n''est jamais réécrit', (SELECT resume_public FROM projets WHERE id = '77777777-0000-0000-0000-000000000003'), 'Résumé validé.');

SELECT pg_temp.ok('plus rien à lire',
  pg_temp.anon(current_setting('t.cle'), 'SELECT jsonb_array_length(public.brouillons_a_traduire())::text'), '0');
UPDATE projets SET enjeux = 'Changed by someone.' WHERE id = '77777777-0000-0000-0000-000000000003';
SELECT pg_temp.ok('un brouillon modifié est relu',
  pg_temp.anon(current_setting('t.cle'), 'SELECT jsonb_array_length(public.brouillons_a_traduire())::text'), '1');
SELECT pg_temp.ok('clé avec « Bearer » et espaces acceptée',
  pg_temp.anon('Bearer ' || current_setting('t.cle') || ' ', 'SELECT jsonb_array_length(public.brouillons_a_traduire())::text'), '1');
SELECT pg_temp.ok('diagnostic sans la clé',
  pg_temp.anon('remplace-par-le-proxy', $$SELECT (public.diagnostic_cle_service() - 'longueur_brute' - 'longueur_nettoyee')::text$$),
  '{"recue": true, "cle_creee": true, "correspond": false, "valeur_bidon": true, "commence_par_bearer": false}');
