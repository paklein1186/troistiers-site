-- Résumés rédigés automatiquement : clé propre, seulement là où rien n'existe, jamais validés, fiche filtrée.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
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

INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, enjeux, enjeux_valide, fiche) VALUES
  ('88888888-0000-0000-0000-000000000001', 'mission', 'Vide', 'sensible', 'deploiement', NULL, false, NULL, false,
   '{"contexte": "Un lieu rural cherche un modèle.", "referent": "Alice", "alias": ["AL"], "sources": ["pv.pdf"], "lieu": "Ferme"}'),
  ('88888888-0000-0000-0000-000000000002', 'projet', 'Complet', 'transparent', 'deploiement', 'Déjà là.', true, 'Enjeux.', true, '{}'),
  ('88888888-0000-0000-0000-000000000003', 'projet', 'Sans enjeux', 'transparent', 'deploiement', 'Résumé validé.', true, NULL, false, '{}');

SELECT set_config('t.cle', public.creer_cle_service('traduction'), false) IS NOT NULL;

SELECT pg_temp.ok('sans clé : refusé', pg_temp.anon(NULL, 'SELECT public.resumes_a_rediger()::text'), 'refusé');
SELECT pg_temp.ok('écriture sans clé : refusée',
  pg_temp.anon(NULL, 'SELECT public.rediger_resume(''88888888-0000-0000-0000-000000000001'', ''x'')'), 'refusé');
SELECT pg_temp.ok('deux projets à rédiger (le complet non)',
  pg_temp.anon(current_setting('t.cle'), 'SELECT string_agg(x ->> ''titre'', '','' ORDER BY x ->> ''titre'') FROM jsonb_array_elements(public.resumes_a_rediger()) x'),
  'Sans enjeux,Vide');
SELECT pg_temp.ok('fiche transmise sans référent, alias ni sources',
  pg_temp.anon(current_setting('t.cle'), 'SELECT string_agg(k, '','' ORDER BY k) FROM jsonb_array_elements(public.resumes_a_rediger()) x, jsonb_object_keys(x -> ''fiche'') k WHERE x ->> ''titre'' = ''Vide'''),
  'contexte,lieu');

SELECT pg_temp.ok('premier jet écrit',
  pg_temp.anon(current_setting('t.cle'), 'SELECT public.rediger_resume(''88888888-0000-0000-0000-000000000001'', ''Un lieu rural invente son modèle.'', ''Trouver un modèle.'')'), 'redige');
SELECT pg_temp.ok('premier jet en brouillon',
  (SELECT resume_public || '|' || resume_valide || '|' || enjeux || '|' || enjeux_valide FROM projets WHERE id = '88888888-0000-0000-0000-000000000001'),
  'Un lieu rural invente son modèle.|false|Trouver un modèle.|false');
SELECT pg_temp.ok('résumé validé jamais écrasé',
  pg_temp.anon(current_setting('t.cle'), 'SELECT public.rediger_resume(''88888888-0000-0000-0000-000000000003'', ''Autre résumé.'', ''Des enjeux.'')'), 'redige');
SELECT pg_temp.ok('seuls les enjeux vides sont remplis',
  (SELECT resume_public || '|' || resume_valide || '|' || enjeux || '|' || enjeux_valide FROM projets WHERE id = '88888888-0000-0000-0000-000000000003'),
  'Résumé validé.|true|Des enjeux.|false');
SELECT pg_temp.ok('abstention : marqué vu',
  pg_temp.anon(current_setting('t.cle'), 'SELECT public.rediger_resume(''88888888-0000-0000-0000-000000000002'')'), 'vu');
SELECT pg_temp.ok('plus rien à rédiger',
  pg_temp.anon(current_setting('t.cle'), 'SELECT jsonb_array_length(public.resumes_a_rediger())::text'), '0');
SELECT pg_temp.ok('la traduction ne relit pas un jet déjà en français',
  pg_temp.anon(current_setting('t.cle'), 'SELECT count(*)::text FROM jsonb_array_elements(public.brouillons_a_traduire()) x WHERE x ->> ''titre'' IN (''Vide'', ''Sans enjeux'')'), '0');
SELECT pg_temp.ok('journal : rédaction notée',
  (SELECT count(*)::text FROM journal WHERE action = 'resume_redige_auto'), '2');

-- « Demander une proposition » (9/12) : rangée à part, jamais dans les champs en place, réservée à la diffusion.
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'equipe', NULL) IS NOT NULL;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'adh@ex.org', 'Adhérente', 'adherent', NULL) IS NOT NULL;
RESET ROLE;
CREATE FUNCTION pg_temp.essai(p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  EXECUTE p_sql INTO r; RETURN COALESCE(r, '∅');
EXCEPTION WHEN insufficient_privilege OR check_violation THEN RETURN 'refusé';
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
SET ROLE service_role;
SELECT pg_temp.ok('un·e adhérent·e ne peut pas demander',
  pg_temp.essai('SELECT public.demander_proposition(''88888888-0000-0000-0000-000000000002'', NULL, ''00000000-0000-0000-0000-0000000000c2'')::text'), 'refusé');
SELECT pg_temp.ok('l''adhérent·e ne lit pas la proposition',
  pg_temp.essai('SELECT public.proposition_projet(''88888888-0000-0000-0000-000000000002'', ''00000000-0000-0000-0000-0000000000c2'')::text'), '∅');
SELECT pg_temp.ok('la coordination demande (projet complet et validé)',
  pg_temp.essai('SELECT public.demander_proposition(''88888888-0000-0000-0000-000000000002'', ''  Plus court.  '', ''00000000-0000-0000-0000-0000000000c1'')::text'), '');
SELECT pg_temp.ok('demande en attente',
  (SELECT (x ->> 'en_attente') || '|' || (x ->> 'consigne') FROM public.proposition_projet('88888888-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c1') x), 'true|Plus court.');
RESET ROLE;
SELECT pg_temp.ok('la tâche voit la demande, avec consigne et textes actuels',
  pg_temp.anon(current_setting('t.cle'), 'SELECT x ->> ''titre'' || ''|'' || (x ->> ''demande'') || ''|'' || (x ->> ''consigne'') || ''|'' || (x ->> ''resume_actuel'') FROM jsonb_array_elements(public.resumes_a_rediger()) x'),
  'Complet|true|Plus court.|Déjà là.');
SELECT pg_temp.ok('proposition rangée à part',
  pg_temp.anon(current_setting('t.cle'), 'SELECT public.rediger_resume(''88888888-0000-0000-0000-000000000002'', ''Nouveau résumé.'', ''Nouveaux enjeux.'')'), 'propose');
SELECT pg_temp.ok('texte validé intact, proposition à côté',
  (SELECT resume_public || '|' || resume_valide || '|' || enjeux || '|' || resume_propose || '|' || enjeux_propose FROM projets WHERE id = '88888888-0000-0000-0000-000000000002'),
  'Déjà là.|true|Enjeux.|Nouveau résumé.|Nouveaux enjeux.');
SELECT pg_temp.ok('demande traitée : plus rien à rédiger',
  pg_temp.anon(current_setting('t.cle'), 'SELECT jsonb_array_length(public.resumes_a_rediger())::text'), '0');
SET ROLE service_role;
SELECT pg_temp.ok('plus en attente',
  (SELECT x ->> 'en_attente' FROM public.proposition_projet('88888888-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c1') x), 'false');
SELECT public.ecarter_proposition('88888888-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c1');
SELECT pg_temp.ok('proposition écartée',
  (SELECT COALESCE(x ->> 'resume', '∅') FROM public.proposition_projet('88888888-0000-0000-0000-000000000002', '00000000-0000-0000-0000-0000000000c1') x), '∅');
RESET ROLE;
