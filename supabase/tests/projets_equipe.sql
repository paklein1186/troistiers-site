-- Liste unique des projets : types, équipe (référent, parties prenantes) → badges et visibilité, vue coordination.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a3', 'obs@ex.org', 'Observateur', 'observateur', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a4', 'ref@ex.org', 'Référente', 'adherent', NULL);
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
\set ref '''00000000-0000-0000-0000-0000000000a4'''
-- Projet créé à la main : une fiche est créée d'office, au type choisi.
INSERT INTO n SELECT 'c', public.creer_projet_manuel('Schémas de développement communaux', 'gt', 'parties_prenantes', NULL, :coord)::text;
INSERT INTO n SELECT 'p', (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid);
\set p '(SELECT v FROM n WHERE k = ''p'')::uuid'
SELECT pg_temp.ok('fiche créée, nature groupe de travail', (SELECT nature FROM public.projets WHERE id = :p), 'groupe_travail');
SELECT pg_temp.ok('membre hors équipe : ne la voit pas',
  (SELECT count(*)::text FROM jsonb_array_elements(public.projets_membre(:adh)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), '0');
SELECT pg_temp.ok('membre : pas d''équipe à lire', COALESCE(public.equipe_projet(:p, :adh)::text, '∅'), '∅');
-- La coordination désigne la référente ; la référente ajoute une partie prenante.
SELECT pg_temp.ok('adhérente : ne désigne pas', pg_temp.essai(format('SELECT public.designer_equipe_projet(%L, %L, %L, %L)', (SELECT v FROM n WHERE k = 'p'), :adh, 'partie_prenante', :adh)), 'refusé');
SELECT public.designer_equipe_projet(:p, :ref, 'referent', :coord);
SELECT pg_temp.ok('badge de référente posé', (SELECT string_agg(ba.badge_code, ',' ORDER BY ba.badge_code) FROM public.badge_attributions ba
  WHERE ba.personne_id = :ref AND ba.portee_id = :p AND ba.statut = 'actif'), 'referent_mission');
SELECT pg_temp.ok('la référente voit le projet, avec son rôle',
  (SELECT x ->> 'role' FROM jsonb_array_elements(public.projets_membre(:ref)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), 'referent');
SELECT pg_temp.ok('la référente gère, sans désigner de référent', (SELECT (e ->> 'peut_gerer') || ',' || (e ->> 'peut_designer_referent') FROM public.equipe_projet(:p, :ref) e), 'true,false');
SELECT public.designer_equipe_projet(:p, :adh, 'partie_prenante', :ref);
SELECT pg_temp.ok('la partie prenante voit le projet',
  (SELECT x ->> 'role' FROM jsonb_array_elements(public.projets_membre(:adh)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), 'partie_prenante');
SELECT pg_temp.ok('badge membre d''équipe posé', (SELECT string_agg(ba.badge_code, ',' ORDER BY ba.badge_code) FROM public.badge_attributions ba
  WHERE ba.personne_id = :adh AND ba.portee_id = :p AND ba.statut = 'actif'), 'membre_equipe');
SELECT pg_temp.ok('partie prenante : lit l''équipe sans la gérer', (SELECT (e ->> 'peut_gerer') || ',' || jsonb_array_length(e -> 'membres') FROM public.equipe_projet(:p, :adh) e), 'false,2');
SELECT pg_temp.ok('la référente ne se fait pas remplacer par elle-même', pg_temp.essai(format('SELECT public.designer_equipe_projet(%L, %L, %L, %L)', (SELECT v FROM n WHERE k = 'p'), :adh, 'referent', :ref)), 'refusé');
SELECT pg_temp.ok('ni « vacant »', pg_temp.essai(format('SELECT public.designer_equipe_projet(%L, NULL, %L, %L)', (SELECT v FROM n WHERE k = 'p'), 'vacant', :ref)), 'refusé');
SELECT pg_temp.ok('ni retirer la coordination (N5, hors équipe)', public.niveau_projet(:coord, :p)::text, '5');
SELECT public.designer_equipe_projet(:p, :adh, NULL, :ref);
SELECT pg_temp.ok('retirée : badge expiré, projet caché',
  (SELECT count(*)::text FROM public.badge_attributions WHERE personne_id = :adh AND portee_id = :p AND statut = 'actif')
  || ',' || (SELECT count(*)::text FROM jsonb_array_elements(public.projets_membre(:adh)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), '0,0');
SELECT public.designer_equipe_projet(:p, NULL, 'vacant', :coord);
SELECT pg_temp.ok('vacant : badge de référente expiré, elle reste partie prenante',
  (SELECT string_agg(ba.badge_code, ',' ORDER BY ba.badge_code) FROM public.badge_attributions ba
   WHERE ba.personne_id = :ref AND ba.portee_id = :p AND ba.statut = 'actif'), 'membre_equipe');
-- Type : la coordination seule ; la nature suit.
SELECT pg_temp.ok('référente : ne change pas le type', pg_temp.essai(format('SELECT public.regler_type_projet(%L, %L, %L)', (SELECT v FROM n WHERE k = 'p'), 'socle', :ref)), 'refusé');
SELECT pg_temp.ok('type inconnu refusé', pg_temp.essai(format('SELECT public.regler_type_projet(%L, %L, %L)', (SELECT v FROM n WHERE k = 'p'), 'coordination', :coord)), 'refusé');
SELECT public.regler_type_projet(:p, 'socle', :coord);
SELECT pg_temp.ok('type socle, nature mission', (SELECT type FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid) || ',' || (SELECT nature FROM public.projets WHERE id = :p), 'socle,mission');
-- Vue coordination : par défaut, la coordination voit comme une adhérente (sauf ses propres projets) ; sur demande, tout.
SELECT pg_temp.ok('coordination, vue membre : projet caché', (SELECT count(*)::text FROM jsonb_array_elements(public.projets_membre(:coord)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), '0');
SELECT pg_temp.ok('coordination, vue coordination : visible', (SELECT count(*)::text FROM jsonb_array_elements(public.projets_membre(:coord, true)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p')), '1');
RESET ROLE;
