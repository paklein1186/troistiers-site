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
-- Cadre et « Rejoindre » depuis la fiche du projet.
INSERT INTO n SELECT 'c2', public.creer_projet_manuel('Réseau des maisons de repos', 'gt', 'membres', NULL, :coord)::text;
INSERT INTO n SELECT 'p2', (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c2')::uuid);
\set p2 '(SELECT v FROM n WHERE k = ''p2'')::uuid'
\set c2 '(SELECT v FROM n WHERE k = ''c2'')::uuid'
SELECT public.designer_equipe_projet(:p2, :ref, 'referent', :coord);
SELECT pg_temp.ok('observateur : pas de cadre à lire', COALESCE(public.cadre_projet(:p2, :obs)::text, '∅'), '∅');
SELECT pg_temp.ok('membre : pas encore de cadre', (SELECT (c ->> 'rang') || ',' || COALESCE(c ->> 'cadre', '∅') FROM public.cadre_projet(:p2, :adh) c), '1,∅');
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos qui ouvrent leurs portes.', '{"attentes": "Une réunion par mois"}', '["Marie"]', :ref);
SELECT pg_temp.ok('membre : cadre v1 lu, sans les personnes pressenties ni les demandes',
  (SELECT (c -> 'cadre' ->> 'version') || ',' || COALESCE(c -> 'cadre' ->> 'pressenties', '∅') || ',' || COALESCE(c ->> 'demandes', '∅') FROM public.cadre_projet(:p2, :adh) c), '1,∅,∅');
SELECT public.rejoindre_chantier(:c2, 1, true, 'Je connais trois maisons de repos à Namur.', :adh);
SELECT pg_temp.ok('demande en attente, vue de la référente',
  (SELECT (c -> 'ma_demande' ->> 'statut') FROM public.cadre_projet(:p2, :adh) c) || ',' || (SELECT jsonb_array_length(c -> 'demandes')::text FROM public.cadre_projet(:p2, :ref) c), 'en_attente,1');
SELECT public.decider_demande((SELECT (c -> 'demandes' -> 0 ->> 'id')::uuid FROM public.cadre_projet(:p2, :ref) c), true, :ref);
SELECT pg_temp.ok('acceptée : partie prenante avec son intention, badge, projet dans « Mes projets »',
  (SELECT m ->> 'intention' FROM jsonb_array_elements(public.equipe_projet(:p2, :adh) -> 'membres') m WHERE m ->> 'id' = :adh)
  || ',' || (SELECT string_agg(ba.badge_code, ',') FROM public.badge_attributions ba WHERE ba.personne_id = :adh AND ba.portee_id = :p2 AND ba.statut = 'actif')
  || ',' || (SELECT x ->> 'role' FROM jsonb_array_elements(public.projets_membre(:adh)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p2')),
  'Je connais trois maisons de repos à Namur.,membre_equipe,partie_prenante');
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos, avec les familles.', '{}', '[]', :ref);
SELECT pg_temp.ok('nouveau cadre : elle doit l''accepter (elle garde l''accès)',
  (SELECT string_agg(e ->> 'nom', ',') FROM jsonb_array_elements((SELECT c -> 'en_retard' FROM public.cadre_projet(:p2, :ref) c)) e)
  || ',' || (SELECT count(*)::text FROM jsonb_array_elements(public.projets_membre(:adh)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p2')),
  'Adhérente,1');
SELECT public.accepter_cadre(:c2, 2, NULL, :adh);
SELECT pg_temp.ok('acceptée : plus en retard', (SELECT COALESCE(string_agg(e ->> 'nom', ','), 'personne') FROM jsonb_array_elements((SELECT c -> 'en_retard' FROM public.cadre_projet(:p2, :ref) c)) e), 'personne');
-- Rubriques, mode d'entrée, droits (décisions de PA du 8/12).
SELECT pg_temp.ok('intention : 300 caractères au plus', pg_temp.essai(format('SELECT public.modifier_intention(%L, %L, %L)', (SELECT v FROM n WHERE k = 'c2'), repeat('a', 301), :adh)), 'refusé');
SELECT pg_temp.ok('type de groupe inconnu refusé', pg_temp.essai(format('SELECT public.publier_cadre(%L, %L, %L, %L, %L)::text', (SELECT v FROM n WHERE k = 'c2'), 'X', '{"type_groupe": "ouvert"}', '[]', :ref)), 'refusé');
SELECT pg_temp.ok('mode inconnu refusé', pg_temp.essai(format('SELECT public.regler_adhesion_chantier(%L, %L, %L)::text', (SELECT v FROM n WHERE k = 'c2'), 'validation', :ref)), 'refusé');
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos.', '{"reunions": "regulieres", "enveloppe": "absente", "confidentialite_niveau": "interne", "type_groupe": "semi_transparent"}', '[]', :ref);
SELECT pg_temp.ok('v3 : partie prenante en lecture seule (badge Lecture)',
  (SELECT droit || ',' || lecture_cadre FROM public.chantier_membres WHERE chantier_id = :c2 AND personne_id = :adh)
  || ',' || (SELECT string_agg(ba.badge_code, ',') FROM public.badge_attributions ba WHERE ba.personne_id = :adh AND ba.portee_id = :p2 AND ba.statut = 'actif'),
  'lecture,true,lecteur_projet');
SELECT pg_temp.ok('en lecture : elle voit toujours la fiche (N4)', public.niveau_projet(:adh, :p2)::text, '4');
SELECT pg_temp.ok('en lecture : plus le droit d''éditer', public.a_droit(:adh, :p2, 'editer')::text, 'false');
SELECT public.accepter_cadre(:c2, 3, NULL, :adh);
SELECT pg_temp.ok('acceptée : édition rendue', (SELECT droit FROM public.chantier_membres WHERE chantier_id = :c2 AND personne_id = :adh)
  || ',' || public.a_droit(:adh, :p2, 'editer')::text, 'edition,true');
SELECT pg_temp.ok('membre : ne règle pas les droits', pg_temp.essai(format('SELECT public.regler_droit_membre(%L, %L, %L, %L)', (SELECT v FROM n WHERE k = 'p2'), :adh, 'lecture', :adh)), 'refusé');
SELECT public.regler_droit_membre(:p2, :adh, 'lecture', :ref);
SELECT pg_temp.ok('la référente la met en lecture', (SELECT m ->> 'droit' FROM jsonb_array_elements(public.equipe_projet(:p2, :ref) -> 'membres') m WHERE m ->> 'id' = :adh), 'lecture');
SELECT pg_temp.ok('le droit de la référente ne se règle pas', pg_temp.essai(format('SELECT public.regler_droit_membre(%L, %L, %L, %L)', (SELECT v FROM n WHERE k = 'p2'), :ref, 'lecture', :coord)), 'refusé');
SELECT public.regler_adhesion_chantier(:c2, 'ferme', :ref);
SELECT pg_temp.ok('fermé : plus de demande possible',
  pg_temp.essai(format('SELECT public.rejoindre_chantier(%L, 3, true, %L, %L)', (SELECT v FROM n WHERE k = 'c2'), 'Je veux aider', :coord)), 'refusé');
RESET ROLE;
-- Type de groupe → visibilité ; demandes dans l'espace coordination.
SET ROLE service_role;
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos.', '{"type_groupe": "transparent"}', '[]', :ref);
SELECT pg_temp.ok('transparent : fiche transparente, chantier public',
  (SELECT sensibilite FROM public.projets WHERE id = :p2) || ',' || (SELECT niveau_affichage FROM public.chantiers WHERE id = :c2), 'transparent,public');
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos.', '{"type_groupe": "ferme"}', '[]', :ref);
SELECT pg_temp.ok('fermé : fiche sensible, chantier parties prenantes',
  (SELECT sensibilite FROM public.projets WHERE id = :p2) || ',' || (SELECT niveau_affichage FROM public.chantiers WHERE id = :c2), 'sensible,parties_prenantes');
SELECT public.regler_adhesion_chantier(:c2, 'sous_validation', :ref);
SELECT public.publier_cadre(:c2, 'Relier les maisons de repos.', '{"type_groupe": "semi_transparent"}', '[]', :ref);
SELECT public.designer_equipe_projet(:p2, :adh, NULL, :ref);
SELECT public.rejoindre_chantier(:c2, (SELECT max(version) FROM public.chantier_cadres WHERE chantier_id = :c2), true, 'Je reviens.', :adh);
SELECT pg_temp.ok('coordination : la demande et son projet', public.nb_demandes_rejoindre(:coord)::text || ','
  || (SELECT (d ->> 'projet') = (SELECT v FROM n WHERE k = 'p2') FROM jsonb_array_elements(public.tableau_rejoindre(:coord) -> 'demandes') d WHERE d ->> 'nom' = 'Adhérente')::text, '1,true');
SELECT pg_temp.ok('référente : pas le compteur de la coordination', pg_temp.essai(format('SELECT public.nb_demandes_rejoindre(%L)::text', :ref)), 'refusé');
RESET ROLE;
SET ROLE service_role;
SELECT pg_temp.ok('accueil de la référente : la demande sur son projet', (SELECT string_agg(d ->> 'nom', ',') FROM jsonb_array_elements(public.mes_demandes_a_traiter(:ref)) d), 'Adhérente');
SELECT pg_temp.ok('les autres : rien', jsonb_array_length(public.mes_demandes_a_traiter(:adh))::text, '0');
SELECT public.designer_equipe_projet(:p2, NULL, 'vacant', :coord);
SELECT pg_temp.ok('vue coordination : projet sans référent repéré',
  (SELECT x ->> 'sans_referent' FROM jsonb_array_elements(public.projets_membre(:coord, true)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p2')), 'true');
-- Vitrine (9/12) : projets_visibles renvoie le type et le statut du chantier.
SELECT pg_temp.ok('chantier renvoyé avec le projet (coordination)',
  (SELECT (x -> 'etat_chantier' ->> 'type') || ':' || (x -> 'etat_chantier' ->> 'statut') FROM jsonb_array_elements(public.projets_visibles(:coord)) x WHERE x ->> 'id' = (SELECT v FROM n WHERE k = 'p2')), 'gt:qualifie');
RESET ROLE;
