-- Chantiers (handbook du 8/12) : captation, salle d'attente, qualification, désignation, grille de lecture,
-- « À publier », activation de quête, fusion avec alias, journal de transition.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c2', 'ref@ex.org', 'Référente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c3', 'pp@ex.org', 'Partie prenante', 'observateur', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c4', 'adh@ex.org', 'Adhérent', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c5', 'obs@ex.org', 'Observateur', 'observateur', NULL);
RESET ROLE;
DELETE FROM badge_attributions WHERE personne_id::text LIKE '00000000-0000-0000-0000-0000000000c%';
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES
  ('00000000-0000-0000-0000-0000000000c1', 'coordination', 'manuel'),
  ('00000000-0000-0000-0000-0000000000c2', 'adherent', 'manuel'),
  ('00000000-0000-0000-0000-0000000000c4', 'adherent', 'manuel') ON CONFLICT DO NOTHING;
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
\set coord '''00000000-0000-0000-0000-0000000000c1'''
\set ref '''00000000-0000-0000-0000-0000000000c2'''
\set pp '''00000000-0000-0000-0000-0000000000c3'''
\set adh '''00000000-0000-0000-0000-0000000000c4'''
\set obs '''00000000-0000-0000-0000-0000000000c5'''

-- Accès direct aux tables : fermé.
SELECT pg_temp.ok('table chantiers fermée aux personnes', pg_temp.en('authenticated', :coord, 'SELECT count(*)::text FROM chantiers'), 'refusé');

-- Captation : le serveur dépose ; sans seuil réglé, tout va en salle d'attente.
SELECT set_config('t.sdc', public.creer_chantier('Schémas de développement communaux', 'gt', NULL, 'GT SDC.', 'pilote', 'm-sdc', NULL)::text, false) IS NOT NULL;
SELECT set_config('t.s1', pg_temp.en('service_role', NULL, format(
  'SELECT public.deposer_signal(''compte_rendu'', ''PV SDC 3/12'', ''On avance sur les SDC.'', NULL, %L, 0.97, NULL, ''pilote'', ''pv-1'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('sans seuil : salle d''attente malgré 0,97', (SELECT statut FROM signaux WHERE id = current_setting('t.s1')::uuid), 'en_attente');
SELECT pg_temp.ok('signal reçu deux fois : un seul', pg_temp.en('service_role', NULL, format(
  'SELECT (public.deposer_signal(''compte_rendu'', ''PV'', ''x'', NULL, %L, 0.97, NULL, ''pilote'', ''pv-1'') = %L)::text', current_setting('t.sdc'), current_setting('t.s1'))), 'true');
SELECT pg_temp.ok('une personne ne dépose pas de signal du Pilote',
  pg_temp.en('authenticated', :coord, 'SELECT public.deposer_signal(''mail'', ''x'', ''x'', NULL, NULL, NULL)::text'), 'refusé');
UPDATE reglages_chantiers SET valeur = '0.9' WHERE cle = 'seuil_rattachement';
SELECT set_config('t.s2', pg_temp.en('service_role', NULL, format(
  'SELECT public.deposer_signal(''transcription'', ''Réunion'', ''y'', NULL, %L, 0.95, NULL, ''pilote'', ''tr-1'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('au-dessus du seuil : rattaché d''office', (SELECT statut || ':' || rattache_auto FROM signaux WHERE id = current_setting('t.s2')::uuid), 'rattache:true');
SELECT set_config('t.s3', pg_temp.en('service_role', NULL, format(
  'SELECT public.deposer_signal(''mail'', ''Mail'', ''z'', NULL, %L, 0.5, NULL, ''pilote'', ''ml-1'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('sous le seuil : salle d''attente avec suggestion', (SELECT statut || ':' || (chantier_suggere::text = current_setting('t.sdc')) FROM signaux WHERE id = current_setting('t.s3')::uuid), 'en_attente:true');

-- Salle d'attente : coordination seule.
SELECT pg_temp.ok('salle d''attente : la coordination voit 2 signaux', pg_temp.en('authenticated', :coord, 'SELECT jsonb_array_length(public.salle_attente_signaux())::text'), '2');
SELECT pg_temp.ok('salle d''attente : un adhérent non', pg_temp.en('authenticated', :adh, 'SELECT public.salle_attente_signaux()::text'), 'refusé');
SELECT pg_temp.ok('rattacher un signal (coordination)', pg_temp.en('authenticated', :coord, format('SELECT public.traiter_signal(%L, %L)::text', current_setting('t.s1'), current_setting('t.sdc'))), '∅');
SELECT pg_temp.ok('le signal est rattaché', (SELECT statut FROM signaux WHERE id = current_setting('t.s1')::uuid), 'rattache');

-- Désignation.
SELECT pg_temp.ok('un adhérent ne désigne pas', pg_temp.en('authenticated', :adh, format('SELECT public.designer_chantier(%L, %L, ''referent'')::text', current_setting('t.sdc'), :adh)), 'refusé');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.designer_chantier(%L, %L, ''referent'')::text', current_setting('t.sdc'), :ref));
SELECT pg_temp.ok('le référent ajoute une partie prenante', pg_temp.en('authenticated', :ref, format('SELECT public.designer_chantier(%L, %L, ''partie_prenante'')::text', current_setting('t.sdc'), :pp)), '∅');
SELECT pg_temp.ok('le référent ne se remplace pas lui-même', pg_temp.en('authenticated', :ref, format('SELECT public.designer_chantier(%L, %L, ''referent'')::text', current_setting('t.sdc'), :pp)), 'refusé');
SELECT pg_temp.ok('un seul référent', (SELECT count(*)::text FROM chantier_membres WHERE chantier_id = current_setting('t.sdc')::uuid AND role = 'referent'), '1');

-- Grille de lecture, niveau « parties prenantes » (défaut de tout chantier).
SELECT pg_temp.ok('niveau par défaut', (SELECT niveau_affichage FROM chantiers WHERE id = current_setting('t.sdc')::uuid), 'parties_prenantes');
SELECT pg_temp.ok('partie prenante : voit la matière', pg_temp.en('authenticated', :pp, format('SELECT (public.fiche_chantier(%L) ? ''matiere'')::text', current_setting('t.sdc'))), 'true');
SELECT pg_temp.ok('partie prenante : pas la file À publier', pg_temp.en('authenticated', :pp, format('SELECT (public.fiche_chantier(%L) ? ''a_publier'')::text', current_setting('t.sdc'))), 'false');
SELECT pg_temp.ok('adhérent : ne voit pas le chantier', pg_temp.en('authenticated', :adh, format('SELECT public.fiche_chantier(%L)::text', current_setting('t.sdc'))), '∅');
SELECT pg_temp.ok('public : rien', pg_temp.en('anon', NULL, format('SELECT public.fiche_chantier(%L)::text', current_setting('t.sdc'))), '∅');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''membres'')::text', current_setting('t.sdc')));
SELECT pg_temp.ok('membres : l''adhérent voit le titre et le référent, pas la synthèse', pg_temp.en('authenticated', :adh, format(
  'SELECT (f->>''titre'') || ''|'' || (f->''referent''->>''nom'') || ''|'' || (f ? ''synthese'')::text FROM public.fiche_chantier(%L) f', current_setting('t.sdc'))),
  'Schémas de développement communaux|Référente|false');
SELECT pg_temp.ok('membres : l''observateur non', pg_temp.en('authenticated', :obs, format('SELECT public.fiche_chantier(%L)::text', current_setting('t.sdc'))), '∅');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''public'')::text', current_setting('t.sdc')));
SELECT pg_temp.ok('public : le titre, jamais le référent', pg_temp.en('anon', NULL, format(
  'SELECT (f->>''titre'') || ''|'' || (f ? ''referent'')::text FROM public.fiche_chantier(%L) f', current_setting('t.sdc'))), 'Schémas de développement communaux|false');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''parties_prenantes'')::text', current_setting('t.sdc')));

-- « Nourrir le Pilote ».
SELECT set_config('t.a1', pg_temp.en('authenticated', :pp, format('SELECT public.nourrir_pilote(%L, ''Compte rendu de terrain'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('apport sur la fiche par une partie prenante : signé, rattaché',
  (SELECT statut || ':' || (auteur_id = :pp) || ':' || (length(empreinte) = 64) FROM signaux WHERE id = current_setting('t.a1')::uuid), 'rattache:true:true');
SELECT pg_temp.ok('apport sur la fiche par un adhérent extérieur : refusé', pg_temp.en('authenticated', :adh, format('SELECT public.nourrir_pilote(%L, ''x'')::text', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('apport général par un adhérent (N2 < 3) : refusé', pg_temp.en('authenticated', :adh, 'SELECT public.nourrir_pilote(NULL, ''Une idée'')::text'), 'refusé');
SELECT set_config('t.a2', pg_temp.en('authenticated', :coord, 'SELECT public.nourrir_pilote(NULL, ''Une idée'')'), false) IS NOT NULL;
SELECT pg_temp.ok('apport général par la coordination : salle d''attente', (SELECT statut FROM signaux WHERE id = current_setting('t.a2')::uuid), 'en_attente');
SELECT pg_temp.ok('apport anonyme refusé', pg_temp.en('anon', NULL, 'SELECT public.nourrir_pilote(NULL, ''x'')::text'), 'refusé');

-- À publier.
SELECT set_config('t.p1', pg_temp.en('service_role', NULL, format(
  'SELECT public.proposer_publication(%L, ''mise_a_jour'', ''Trois communes ont rejoint le GT.'', NULL, ''membres'', ''Namur, Ciney et Rochefort rejoignent.'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('le référent voit la proposition et sa phrase source', pg_temp.en('authenticated', :ref, format(
  'SELECT public.fiche_chantier(%L)->''a_publier''->0->>''phrase_source''', current_setting('t.sdc'))), 'Namur, Ciney et Rochefort rejoignent.');
SELECT pg_temp.ok('une partie prenante ne valide pas', pg_temp.en('authenticated', :pp, format('SELECT public.decider_publication(%L, true)', current_setting('t.p1'))), 'refusé');
SELECT pg_temp.ok('le référent valide', pg_temp.en('authenticated', :ref, format('SELECT public.decider_publication(%L, true)', current_setting('t.p1'))), 'valide');
SELECT pg_temp.ok('mise à jour publiée au niveau membres', (SELECT niveau || ':' || texte FROM chantier_mises_a_jour WHERE chantier_id = current_setting('t.sdc')::uuid), 'membres:Trois communes ont rejoint le GT.');

-- Cadre pour rejoindre (note complémentaire au pont, 8/12).
SELECT pg_temp.ok('sans cadre : activation refusée, ce qui manque est dit', pg_temp.en('authenticated', :ref, format(
  'SELECT array_to_string(public.manques_activation(%L), '','')', current_setting('t.sdc'))), 'pas de cadre publié');
SELECT pg_temp.ok('sans cadre : on ne peut pas rejoindre', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 1, true, ''Je veux aider'')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('une partie prenante ne publie pas le cadre', pg_temp.en('authenticated', :pp, format(
  'SELECT public.publier_cadre(%L, ''x'', ''{}'')::text', current_setting('t.sdc'))), 'refusé');
SELECT set_config('t.pc', pg_temp.en('service_role', NULL, format(
  'SELECT public.proposer_publication(%L, ''cadre'', ''Premier jet'', NULL, NULL, NULL, NULL, NULL, %L::jsonb)', current_setting('t.sdc'),
  '{"intention": "Outiller les communes pour leurs SDC.", "modalites": {"qui_peut_entrer": "membres", "attentes": "une réunion par mois", "confidentialite": "contenus partagés sous CC BY-SA", "duree": "2027"}}')), false) IS NOT NULL;
SELECT pg_temp.ok('premier jet du Pilote : validé par le référent → cadre v1', pg_temp.en('authenticated', :ref, format(
  'SELECT public.decider_publication(%L, true)', current_setting('t.pc'))), 'valide');
SELECT pg_temp.ok('cadre v1 publié', (SELECT version || ':' || intention || ':' || (modalites->>'attentes') FROM chantier_cadres WHERE chantier_id = current_setting('t.sdc')::uuid),
  '1:Outiller les communes pour leurs SDC.:une réunion par mois');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''membres'')::text', current_setting('t.sdc')));
SELECT pg_temp.ok('un adhérent voit le cadre', pg_temp.en('authenticated', :adh, format('SELECT public.fiche_chantier(%L)->''cadre''->>''version''', current_setting('t.sdc'))), '1');
SELECT pg_temp.ok('rejoindre : modalités non acceptées → refusé', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 1, false, ''Je veux aider'')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('rejoindre : ancienne version du cadre → refusé', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 0, true, ''Je veux aider'')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('rejoindre : intention vide → refusé', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 1, true, ''  '')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('rejoindre : intention trop longue → refusé', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 1, true, %L)', current_setting('t.sdc'), repeat('x', 401))), 'refusé');
SELECT pg_temp.ok('rejoindre : demande en attente (validation par défaut)', pg_temp.en('authenticated', :adh, format(
  'SELECT public.rejoindre_chantier(%L, 1, true, ''Je connais bien le SDC de Ciney.'')', current_setting('t.sdc'))), 'en_attente');
SELECT pg_temp.ok('l''observateur ne voit pas le chantier, ne le rejoint pas', pg_temp.en('authenticated', :obs, format(
  'SELECT public.rejoindre_chantier(%L, 1, true, ''x'')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('la coordination voit la demande au tableau', pg_temp.en('authenticated', :coord,
  'SELECT public.tableau_rejoindre()->''demandes''->0->>''intention'''), 'Je connais bien le SDC de Ciney.');
SELECT pg_temp.ok('le référent voit la demande sur la fiche', pg_temp.en('authenticated', :ref, format(
  'SELECT jsonb_array_length(public.fiche_chantier(%L)->''demandes'')::text', current_setting('t.sdc'))), '1');
SELECT pg_temp.ok('la demandeuse ne s''accepte pas elle-même', pg_temp.en('authenticated', :adh, format(
  'SELECT public.decider_demande(%L, true)::text', (SELECT id FROM chantier_demandes WHERE statut = 'en_attente'))), 'refusé');
SELECT pg_temp.en('authenticated', :ref, format('SELECT public.decider_demande(%L, true)::text', (SELECT id FROM chantier_demandes WHERE statut = 'en_attente')));
SELECT pg_temp.ok('acceptée : partie prenante avec intention et version', (SELECT role || ':' || intention || ':' || cadre_version FROM chantier_membres
  WHERE chantier_id = current_setting('t.sdc')::uuid AND personne_id = :adh), 'partie_prenante:Je connais bien le SDC de Ciney.:1');
SELECT pg_temp.ok('tagline dans la liste des membres', pg_temp.en('authenticated', :adh, format(
  'SELECT m->>''intention'' FROM jsonb_array_elements(public.fiche_chantier(%L)->''membres'') m WHERE m->>''id'' = %L', current_setting('t.sdc'), :adh)),
  'Je connais bien le SDC de Ciney.');
SELECT pg_temp.ok('la personne modifie sa tagline', pg_temp.en('authenticated', :adh, format(
  'SELECT public.modifier_intention(%L, ''Ciney et Rochefort.'')::text', current_setting('t.sdc'))), '∅');
SELECT pg_temp.en('authenticated', :ref, format('SELECT public.publier_cadre(%L, ''Outiller les communes, version 2.'', ''{"attentes": "deux réunions"}'')::text', current_setting('t.sdc')));
SELECT pg_temp.ok('nouveau cadre : membres à relancer au tableau (sans la référente)', pg_temp.en('authenticated', :coord,
  'SELECT string_agg(x->>''nom'' || '':'' || COALESCE(x->>''version_acceptee'', ''-''), '','' ORDER BY x->>''nom'') FROM jsonb_array_elements(public.tableau_rejoindre()->''cadre_non_accepte'') x'),
  'Adhérent:1,Partie prenante:-');
SELECT pg_temp.ok('accepter une ancienne version : refusé', pg_temp.en('authenticated', :adh, format('SELECT public.accepter_cadre(%L, 1)::text', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.en('authenticated', :adh, format('SELECT public.accepter_cadre(%L, 2)::text', current_setting('t.sdc')));
SELECT pg_temp.ok('version 2 acceptée', (SELECT cadre_version::text FROM chantier_membres WHERE chantier_id = current_setting('t.sdc')::uuid AND personne_id = :adh), '2');
SELECT pg_temp.ok('chantier ouvert : acceptée d''office', pg_temp.en('authenticated', :obs, format(
  'SELECT public.regler_adhesion_chantier(%L, ''ouvert'')::text', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.en('authenticated', :ref, format('SELECT public.regler_adhesion_chantier(%L, ''ouvert'')::text', current_setting('t.sdc')));
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''public'')::text', current_setting('t.sdc')));
SELECT pg_temp.ok('chantier ouvert : l''observateur rejoint d''office', pg_temp.en('authenticated', :obs, format(
  'SELECT public.rejoindre_chantier(%L, 2, true, ''Je découvre.'')', current_setting('t.sdc'))), 'acceptee');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''parties_prenantes'')::text', current_setting('t.sdc')));
DELETE FROM chantier_membres WHERE personne_id = :obs;
SELECT pg_temp.ok('paquet d''activation : cadre v2 et membres avec intention', pg_temp.en('authenticated', :ref, format(
  'SELECT (p->''cadre''->>''version'') || '':'' || jsonb_array_length(p->''membres'') FROM public.paquet_activation(%L) p', current_setting('t.sdc'))), '2:3');

-- Activation de quête : chantier qualifié, référent, cadre ; champ de quête périmé si la quête a changé.
SELECT pg_temp.ok('le référent peut activer', pg_temp.en('authenticated', :ref, format('SELECT public.peut_activer_quete(%L)::text', current_setting('t.sdc'))), 'true');
SELECT pg_temp.ok('une partie prenante non', pg_temp.en('authenticated', :pp, format('SELECT public.peut_activer_quete(%L)::text', current_setting('t.sdc'))), 'false');
SELECT pg_temp.ok('le référent enregistre la quête créée', pg_temp.en('authenticated', :ref, format(
  'SELECT public.enregistrer_quete_chantier(%L, ''aaaaaaaa-0000-0000-0000-000000000001'')::text', current_setting('t.sdc'))), '∅');
SELECT set_config('t.p2', pg_temp.en('service_role', NULL, format(
  'SELECT public.proposer_publication(%L, ''ctg_champ'', ''Nouvelle description'', ''description'', NULL, ''phrase'', NULL, ''2026-12-08T10:00'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('quête active : demandes sur ChangeTheGame seulement', pg_temp.en('authenticated', :obs, format(
  'SELECT public.rejoindre_chantier(%L, 2, true, ''x'')', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('quête modifiée depuis : proposition périmée', pg_temp.en('authenticated', :ref, format('SELECT public.decider_publication(%L, true, NULL, ''2026-12-08T11:00'')', current_setting('t.p2'))), 'perime');
SELECT set_config('t.p3', pg_temp.en('service_role', NULL, format(
  'SELECT public.proposer_publication(%L, ''ctg_champ'', ''Statut'', ''status'', NULL, NULL, NULL, ''v1'')', current_setting('t.sdc'))), false) IS NOT NULL;
SELECT pg_temp.ok('quête inchangée : validée', pg_temp.en('authenticated', :ref, format('SELECT public.decider_publication(%L, true, NULL, ''v1'')', current_setting('t.p3'))), 'valide');
SELECT pg_temp.en('authenticated', :ref, format('SELECT public.noter_publication_ecrite(%L)::text', current_setting('t.p3')));
SELECT pg_temp.ok('écrite', (SELECT statut FROM file_publication WHERE id = current_setting('t.p3')::uuid), 'ecrit');

-- Cas test 2 : La Louvière, mission intime, sans quête, sensible.
SELECT set_config('t.ll', pg_temp.en('authenticated', :coord, 'SELECT public.creer_chantier(''La Louvière'', ''mission_accompagnants'')'), false) IS NOT NULL;
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''sensible'')::text', current_setting('t.ll')));
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.designer_chantier(%L, %L, ''referent'')::text', current_setting('t.ll'), :ref));
SELECT pg_temp.ok('sensible : la coordination voit', pg_temp.en('authenticated', :coord, format('SELECT public.fiche_chantier(%L)->>''titre''', current_setting('t.ll'))), 'La Louvière');
SELECT pg_temp.ok('sensible : même le référent ne voit pas', pg_temp.en('authenticated', :ref, format('SELECT public.fiche_chantier(%L)::text', current_setting('t.ll'))), '∅');
SELECT pg_temp.ok('sensible : le référent n''active pas de quête', pg_temp.en('authenticated', :ref, format('SELECT public.peut_activer_quete(%L)::text', current_setting('t.ll'))), 'false');
SELECT pg_temp.ok('« vacant, coordination » compte comme désignation', pg_temp.en('authenticated', :coord, format(
  'SELECT public.designer_chantier(%L, NULL, ''vacant'')::text || array_to_string(public.manques_activation(%L), '','')', current_setting('t.ll'), current_setting('t.ll'))),
  'pas de cadre publié');
SELECT pg_temp.ok('vacant réservé à la coordination', pg_temp.en('authenticated', :ref, format('SELECT public.designer_chantier(%L, NULL, ''vacant'')::text', current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.ok('prochaine action (coordination)', pg_temp.en('authenticated', :coord, format(
  'SELECT (public.ecrire_action(%L, ''Rencontre avec la commune'', ''2026-12-15'') IS NOT NULL)::text', current_setting('t.ll'))), 'true');

-- Chantier non qualifié : pas d'activation.
SELECT set_config('t.q', pg_temp.en('authenticated', :coord, 'SELECT public.chantier_depuis_quete(''bbbbbbbb-0000-0000-0000-000000000002'', ''Quête née sur CTG'')'), false) IS NOT NULL;
SELECT pg_temp.ok('quête née sur CTG : chantier d''office, type à confirmer', (SELECT provenance || ':' || statut || ':' || type_confirme FROM chantiers WHERE id = current_setting('t.q')::uuid), 'ctg:qualifie:false');
SELECT pg_temp.ok('quête née sur CTG : idempotent', pg_temp.en('authenticated', :coord, format(
  'SELECT (public.chantier_depuis_quete(''bbbbbbbb-0000-0000-0000-000000000002'', ''x'') = %L)::text', current_setting('t.q'))), 'true');
SELECT set_config('t.aq', public.creer_chantier('À qualifier', NULL)::text, false) IS NOT NULL;
UPDATE chantiers SET statut = 'a_qualifier' WHERE id = current_setting('t.aq')::uuid;
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.designer_chantier(%L, %L, ''referent'')::text', current_setting('t.aq'), :adh));
SELECT pg_temp.ok('non qualifié : invisible même du référent désigné', pg_temp.en('authenticated', :adh, format('SELECT public.fiche_chantier(%L)::text', current_setting('t.aq'))), '∅');
SELECT pg_temp.ok('non qualifié : le référent n''enregistre pas de quête', pg_temp.en('authenticated', :adh, format(
  'SELECT public.enregistrer_quete_chantier(%L, ''cccccccc-0000-0000-0000-000000000003'')::text', current_setting('t.aq'))), 'refusé');

-- Opportunités à saisir.
SELECT set_config('t.op', public.creer_chantier('Appel FRB', 'opportunite')::text, false) IS NOT NULL;
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.qualifier_chantier(%L, NULL, NULL, ''membres'')::text', current_setting('t.op')));
SELECT pg_temp.ok('opportunité sans porteur visible des adhérents', pg_temp.en('authenticated', :adh, 'SELECT string_agg(x->>''titre'', '','') FROM jsonb_array_elements(public.opportunites_a_saisir()) x'), 'Appel FRB');
SELECT pg_temp.ok('pas de l''observateur', pg_temp.en('authenticated', :obs, 'SELECT jsonb_array_length(public.opportunites_a_saisir())::text'), '0');

-- Fusion : alias, matière et membres déplacés, l'ancien identifiant mène à la cible.
SELECT set_config('t.dbl', public.creer_chantier('SDC (doublon base)', 'gt', NULL, NULL, 'base', 'projet-42')::text, false) IS NOT NULL;
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.designer_chantier(%L, %L, ''partie_prenante'')::text', current_setting('t.dbl'), :adh));
SELECT pg_temp.ok('fusion refusée à un adhérent', pg_temp.en('authenticated', :adh, format('SELECT public.fusionner_chantiers(%L, %L)::text', current_setting('t.dbl'), current_setting('t.sdc'))), 'refusé');
SELECT pg_temp.en('authenticated', :coord, format('SELECT public.fusionner_chantiers(%L, %L)::text', current_setting('t.dbl'), current_setting('t.sdc')));
SELECT pg_temp.ok('alias : provenance et origine gardées', (SELECT provenance || ':' || origine_id FROM chantier_alias WHERE ancien_id = current_setting('t.dbl')::uuid), 'base:projet-42');
SELECT pg_temp.ok('ancien identifiant → fiche cible', pg_temp.en('authenticated', :adh, format('SELECT public.fiche_chantier(%L)->>''titre''', current_setting('t.dbl'))), 'Schémas de développement communaux');
SELECT pg_temp.ok('union des parties prenantes, référent inchangé', (SELECT string_agg(role, ',' ORDER BY role) FROM chantier_membres WHERE chantier_id = current_setting('t.sdc')::uuid), 'partie_prenante,partie_prenante,referent');

-- Journal de transition.
SELECT pg_temp.en('authenticated', :coord, format(
  'SELECT public.noter_transition(''lot-1'', ''lier'', true, ''{"pilote":"m-sdc","ctg":"aaaaaaaa-0000-0000-0000-000000000001"}'', %L)::text', current_setting('t.sdc')));
SELECT pg_temp.ok('journal : décision à blanc, par la coordination', pg_temp.en('authenticated', :coord,
  'SELECT string_agg((j->>''action'') || '':'' || (j->>''a_blanc'') || '':'' || (j->''sources''->>''pilote''), '','') FROM jsonb_array_elements(public.journal_lot(''lot-1'')) j'), 'lier:true:m-sdc');
SELECT pg_temp.ok('journal : refusé hors coordination', pg_temp.en('authenticated', :ref, 'SELECT public.journal_lot(''lot-1'')::text'), 'refusé');
DO $$ BEGIN PERFORM public.creer_chantier('x', 'gt', NULL, NULL, 'pilote', 'm-sdc'); RAISE NOTICE 'doublon accepté';
EXCEPTION WHEN unique_violation THEN PERFORM set_config('t.doublon', 'refusé', false); END $$;
SELECT pg_temp.ok('provenance + origine uniques', current_setting('t.doublon', true), 'refusé');

-- Retour en arrière.
\i supabase/rollbacks/20261209120000_chantiers_modele.sql
SELECT pg_temp.ok('retour en arrière : tables retirées', (SELECT count(*)::text FROM pg_tables WHERE tablename IN ('chantiers', 'signaux', 'journal_transition')), '0');
