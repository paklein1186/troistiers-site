-- Perméabilité Pilote ↔ base ↔ ChangeTheGame, étape 1 (décision du 4/12) : classes, visibilité des tâches,
-- registre des personnes, entités liées, heures déclarées.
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
CREATE FUNCTION pg_temp.cl(p_id text) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(public.classe_projet(p), 'aucune') FROM public.projets p WHERE p.id = p_id::uuid $$;
CREATE FUNCTION pg_temp.reg(p_id text) RETURNS text LANGUAGE sql AS $$
  SELECT string_agg(nom || '=' || niveau, ',' ORDER BY nom) FROM public.registre_projet(p_id::uuid) $$;
-- Un appel puis une vérification dans la même requête ne verraient pas l'effet de l'appel (même instantané) :
-- pg_temp.n() lit l'état à jour.
CREATE FUNCTION pg_temp.n(p_sql text) RETURNS text LANGUAGE plpgsql VOLATILE AS $$
DECLARE r text; BEGIN EXECUTE p_sql INTO r; RETURN COALESCE(r, '∅'); END $$;

-- Personnes : coordination (a1), adhérente (b2), référente du projet (c3), autre adhérente (d4), ancienne (e5).
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coord', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adh', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c3', 'ref@ex.org', 'Ref', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000d4', 'autre@ex.org', 'Autre', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000e5', 'ancien@ex.org', 'Ancien', 'adherent', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;

-- Projets : P1 mission, P2 idée, P3 groupe de travail, R racine d'un Pilote (couloirs avec codes de chantier),
-- M1 mission du Pilote classée socle-admin, M2 mission classée gt-pistes, M3 projet dont les tâches sont au chantier FIN.
INSERT INTO projets (id, nature, titre, sensibilite, etape, couloirs, parent_id, source_pilote, ref_externe) VALUES
  ('77777777-0000-0000-0000-000000000001', 'mission', 'Mission test', 'semi_sensible', 'deploiement', '[]', NULL, NULL, NULL),
  ('77777777-0000-0000-0000-000000000002', 'idee', 'Idée test', 'semi_sensible', 'emergence', '[]', NULL, NULL, NULL),
  ('77777777-0000-0000-0000-000000000003', 'groupe_travail', 'GT test', 'transparent', 'deploiement', '[]', NULL, NULL, NULL),
  ('77777777-0000-0000-0000-0000000000a0', 'projet', 'Pilote racine', 'sensible', 'deploiement',
   '[{"nom": "Finances", "code": "FIN"}, {"nom": "Projets", "code": "PROJ"}]', NULL, NULL, NULL);
INSERT INTO projets (id, nature, titre, sensibilite, etape, parent_id, source_pilote, ref_externe) VALUES
  ('77777777-0000-0000-0000-0000000000a1', 'mission', 'Mission compta', 'sensible', 'deploiement',
   '77777777-0000-0000-0000-0000000000a0', 'pilote-test', 'pilote-test:mission:m1'),
  ('77777777-0000-0000-0000-0000000000a2', 'mission', 'Piste test', 'semi_sensible', 'emergence',
   '77777777-0000-0000-0000-0000000000a0', 'pilote-test', 'pilote-test:mission:m2'),
  ('77777777-0000-0000-0000-0000000000a3', 'projet', 'Budget 2027', 'sensible', 'deploiement',
   '77777777-0000-0000-0000-0000000000a0', NULL, NULL);
INSERT INTO pilote_classement (source, type, ref, famille) VALUES
  ('pilote-test', 'mission', 'm1', 'socle-admin'), ('pilote-test', 'mission', 'm2', 'gt-pistes');
INSERT INTO taches (projet_id, titre, couloir, provenance) VALUES
  ('77777777-0000-0000-0000-0000000000a3', 'Clôture des comptes', 'Finances', 'site'),
  ('77777777-0000-0000-0000-0000000000a3', 'Prévisionnel', 'Finances', 'site'),
  ('77777777-0000-0000-0000-0000000000a3', 'Dossier', 'Projets', 'site');
INSERT INTO badge_attributions (personne_id, badge_code, source, portee_type, portee_id) VALUES
  ('00000000-0000-0000-0000-0000000000c3', 'referent_mission', 'manuel', 'projet', '77777777-0000-0000-0000-000000000001') ON CONFLICT DO NOTHING;

-- 1. Classes
SELECT pg_temp.ok('quatre classes, dans l''ordre', (SELECT string_agg(code || ':' || visibilite_ctg, ',' ORDER BY ordre) FROM classes_quete),
  'mission:membres,structurant:membres,groupe_travail:publique,socle:equipe');
SELECT pg_temp.ok('nature mission → mission', pg_temp.cl('77777777-0000-0000-0000-000000000001'), 'mission');
SELECT pg_temp.ok('nature idée → aucune (pas une quête)', pg_temp.cl('77777777-0000-0000-0000-000000000002'), 'aucune');
SELECT pg_temp.ok('groupe de travail → groupe_travail', pg_temp.cl('77777777-0000-0000-0000-000000000003'), 'groupe_travail');
SELECT pg_temp.ok('famille socle-admin → socle', pg_temp.cl('77777777-0000-0000-0000-0000000000a1'), 'socle');
SELECT pg_temp.ok('famille gt-pistes → aucune, même si la nature est mission', pg_temp.cl('77777777-0000-0000-0000-0000000000a2'), 'aucune');
SELECT pg_temp.ok('chantier le plus fréquent des tâches (FIN) → socle', pg_temp.cl('77777777-0000-0000-0000-0000000000a3'), 'socle');
SELECT pg_temp.ok('chantier_projet', (SELECT public.chantier_projet(p) FROM projets p WHERE id = '77777777-0000-0000-0000-0000000000a3'), 'FIN');

SELECT pg_temp.ok('régler la classe : adhérente refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_classe('77777777-0000-0000-0000-000000000001', 'structurant')::text$q$), 'refusé');
SELECT pg_temp.ok('régler la classe : coordination', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_classe('77777777-0000-0000-0000-000000000001', 'structurant')::text$q$), '∅');
SELECT pg_temp.ok('classe réglée l''emporte', pg_temp.cl('77777777-0000-0000-0000-000000000001'), 'structurant');
SELECT pg_temp.ok('classe inconnue refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_classe('77777777-0000-0000-0000-000000000001', 'galaxie')::text$q$), 'refusé');
SELECT pg_temp.ok('régler une copie du Pilote : permis', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_classe('77777777-0000-0000-0000-0000000000a2', 'structurant')::text$q$) || ' ' || pg_temp.n($$SELECT pg_temp.cl('77777777-0000-0000-0000-0000000000a2')$$), '∅ structurant');
SELECT pg_temp.ok('rendre à la correspondance', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_classe('77777777-0000-0000-0000-000000000001', NULL)::text$q$) || ' ' || pg_temp.n($$SELECT pg_temp.cl('77777777-0000-0000-0000-000000000001')$$), '∅ mission');
SELECT pg_temp.ok('réglage journalisé', (SELECT count(*)::text FROM journal WHERE action = 'classe_projet'), '3');

-- 2. Visibilité des tâches
INSERT INTO taches (id, projet_id, titre, provenance, ouverte_contribution) VALUES
  ('88888888-0000-0000-0000-000000000001', '77777777-0000-0000-0000-000000000001', 'Ouverte dès le départ', 'site', true),
  ('88888888-0000-0000-0000-000000000002', '77777777-0000-0000-0000-000000000001', 'Interne', 'site', false);
SELECT pg_temp.ok('ouverte_contribution à la création → ouverte', (SELECT visibilite FROM taches WHERE id = '88888888-0000-0000-0000-000000000001'), 'ouverte');
UPDATE taches SET visibilite = 'interne' WHERE id = '88888888-0000-0000-0000-000000000001';
SELECT pg_temp.ok('visibilite interne → ouverte_contribution faux', (SELECT ouverte_contribution::text FROM taches WHERE id = '88888888-0000-0000-0000-000000000001'), 'false');
UPDATE taches SET ouverte_contribution = true WHERE id = '88888888-0000-0000-0000-000000000001';
SELECT pg_temp.ok('ouverte_contribution vrai → ouverte', (SELECT visibilite FROM taches WHERE id = '88888888-0000-0000-0000-000000000001'), 'ouverte');
SELECT pg_temp.ok('valeur inconnue refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.regler_visibilite_tache('88888888-0000-0000-0000-000000000002', 'publique')::text$q$), 'refusé');
SELECT pg_temp.ok('ouvrir une tâche : adhérente refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_visibilite_tache('88888888-0000-0000-0000-000000000002', 'ouverte')::text$q$), 'refusé');
SELECT pg_temp.ok('ouvrir une tâche : référente', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.regler_visibilite_tache('88888888-0000-0000-0000-000000000002', 'ouverte')::text$q$)
  || ' ' || pg_temp.n($$SELECT visibilite || '/' || ouverte_contribution FROM taches WHERE id = '88888888-0000-0000-0000-000000000002'$$), '∅ ouverte/true');

-- 3. Registre
SELECT pg_temp.ok('badge référent → lead', pg_temp.reg('77777777-0000-0000-0000-000000000001'), 'Ref=lead');
SELECT pg_temp.ok('s''inscrire soi-même en suivi', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'suivi')::text$q$), '∅');
SELECT pg_temp.ok('se déclarer soi-même contributrice : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'contributeur')::text$q$), 'refusé');
SELECT pg_temp.ok('inscrire quelqu''un d''autre : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000d4', 'suivi')::text$q$), 'refusé');
SELECT pg_temp.ok('la référente nomme une contributrice', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'contributeur')::text$q$), '∅');
SELECT pg_temp.ok('redescendre soi-même en suivi : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'suivi')::text$q$), 'refusé');
SELECT pg_temp.ok('provenance ctg depuis le navigateur : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000d4', 'equipe', NULL, 'ctg')::text$q$), 'refusé');
SELECT pg_temp.ok('provenance ctg par le serveur', pg_temp.en('service_role', NULL,
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000d4', 'suivi', NULL, 'ctg')::text$q$), '∅');
INSERT INTO badge_attributions (personne_id, badge_code, source, portee_type, portee_id) VALUES
  ('00000000-0000-0000-0000-0000000000d4', 'membre_equipe', 'changethegame', 'projet', '77777777-0000-0000-0000-000000000001') ON CONFLICT DO NOTHING;
INSERT INTO acces_anciens (projet_id, personne_id, jusqu_au) VALUES
  ('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000e5', now() + interval '3 months');
SELECT pg_temp.ok('registre : table + badges + anciens, le plus haut l''emporte', pg_temp.reg('77777777-0000-0000-0000-000000000001'),
  'Adh=contributeur,Ancien=suivi,Autre=equipe,Ref=lead');
SELECT pg_temp.ok('provenance du badge CTG', (SELECT provenance FROM public.registre_projet('77777777-0000-0000-0000-000000000001') WHERE nom = 'Autre'), 'ctg');
UPDATE acces_anciens SET jusqu_au = now() - interval '1 day' WHERE personne_id = '00000000-0000-0000-0000-0000000000e5';
SELECT pg_temp.ok('lecture des anciens échue : sorti du registre', pg_temp.reg('77777777-0000-0000-0000-000000000001'),
  'Adh=contributeur,Autre=equipe,Ref=lead');
SELECT pg_temp.ok('se retirer soi-même', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', NULL)::text$q$)
  || ' ' || pg_temp.n($$SELECT pg_temp.reg('77777777-0000-0000-0000-000000000001')$$), '∅ Autre=equipe,Ref=lead');
SELECT pg_temp.ok('niveau inconnu refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_registre('77777777-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'observateur')::text$q$), 'refusé');
SELECT pg_temp.ok('registre_projet fermé au navigateur', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT count(*)::text FROM public.registre_projet('77777777-0000-0000-0000-000000000001')$q$), 'refusé');
SELECT pg_temp.ok('table du registre illisible directement', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT count(*)::text FROM projet_registre$q$), '0');
SELECT pg_temp.ok('registre journalisé', (SELECT count(*)::text FROM journal WHERE action = 'registre_projet'), '4');

-- 4. Entités liées
SELECT pg_temp.ok('lier un lieu (guilde CTG)', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'GUILD', 'abc-123', 'Ferme de Bierges', 'lieu_concerne')::text$q$), '∅');
SELECT pg_temp.ok('lier deux fois : une seule ligne, nom mis à jour', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'GUILD', 'abc-123', 'La Ferme de Bierges', 'lieu_concerne')::text$q$)
  || ' ' || pg_temp.n($$SELECT count(*) || ' ' || max(entite_nom) FROM projet_entites$$), '∅ 1 La Ferme de Bierges');
SELECT pg_temp.ok('même entité, autre rôle : deux lignes', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'GUILD', 'abc-123', 'La Ferme de Bierges', 'partenaire')::text$q$)
  || ' ' || pg_temp.n($$SELECT count(*) FROM projet_entites$$), '∅ 2');
SELECT pg_temp.ok('entité sans fiche, doublon à la casse près', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'AUTRE', NULL, 'Fondation Roi Baudouin', 'financeur')::text
    || public.lier_entite('77777777-0000-0000-0000-000000000001', 'AUTRE', '', ' fondation roi baudouin ', 'financeur')::text$q$)
  || ' ' || pg_temp.n($$SELECT count(*) FROM projet_entites WHERE role = 'financeur'$$), '∅ 1');
SELECT pg_temp.ok('rôle inconnu refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'COMPANY', 'x1', 'Acme', 'sponsor')::text$q$), 'refusé');
SELECT pg_temp.ok('GUILD sans identifiant refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'GUILD', NULL, 'Sans fiche', 'partenaire')::text$q$), 'refusé');
SELECT pg_temp.ok('lier : adhérente refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'COMPANY', 'x1', 'Acme', 'commanditaire')::text$q$), 'refusé');
SELECT pg_temp.ok('délier', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.lier_entite('77777777-0000-0000-0000-000000000001', 'AUTRE', NULL, 'FONDATION ROI BAUDOUIN', 'financeur', true)::text$q$)
  || ' ' || pg_temp.n($$SELECT count(*) FROM projet_entites$$), '∅ 2');

-- 5. Heures
SELECT pg_temp.ok('heures : personne hors projet refusée', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000b2',
  $q$SELECT public.declarer_heures('88888888-0000-0000-0000-000000000001', 2)::text$q$), 'refusé');
SELECT pg_temp.ok('heures : membre d''équipe (badge CTG)', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000d4',
  $q$SELECT (public.declarer_heures('88888888-0000-0000-0000-000000000001', 2.5, NULL, 'atelier') IS NOT NULL)::text$q$), 'true');
SELECT pg_temp.ok('heures : déclarer pour une autre sans gérer : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000d4',
  $q$SELECT public.declarer_heures('88888888-0000-0000-0000-000000000001', 1, NULL, NULL, '00000000-0000-0000-0000-0000000000c3')::text$q$), 'refusé');
SELECT pg_temp.ok('heures : la référente pour une autre', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT (public.declarer_heures('88888888-0000-0000-0000-000000000002', 1, NULL, NULL, '00000000-0000-0000-0000-0000000000d4') IS NOT NULL)::text$q$), 'true');
SELECT pg_temp.ok('heures : zéro refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000c3',
  $q$SELECT public.declarer_heures('88888888-0000-0000-0000-000000000001', 0)::text$q$), 'refusé');
SELECT pg_temp.ok('heures ctg depuis le navigateur : refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.declarer_heures('88888888-0000-0000-0000-000000000001', 3, NULL, NULL, NULL, 'ctg', 'h-1')::text$q$), 'refusé');
SELECT pg_temp.ok('heures ctg par le serveur, deux fois la même : une ligne', pg_temp.en('service_role', NULL,
  $q$SELECT (public.declarer_heures('88888888-0000-0000-0000-000000000001', 3, NULL, NULL, '00000000-0000-0000-0000-0000000000d4', 'ctg', 'h-1')
           = public.declarer_heures('88888888-0000-0000-0000-000000000001', 4, NULL, NULL, '00000000-0000-0000-0000-0000000000d4', 'ctg', 'h-1'))::text$q$)
  || ' ' || pg_temp.n($$SELECT count(*) || ' ' || max(heures) FROM heures_taches WHERE provenance = 'ctg'$$), 'true 1 4.00');
SELECT pg_temp.ok('heures du projet', (SELECT (h ->> 'total') || ' ' || (h ->> 'personnes') || ' ' || (h -> 'par_provenance' ->> 'ctg')
  FROM public.heures_projet('77777777-0000-0000-0000-000000000001') h), '7.50 1 4.00');
SELECT pg_temp.ok('heures_projet fermé au navigateur', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.heures_projet('77777777-0000-0000-0000-000000000001')::text$q$), 'refusé');

-- Décision C du 4/12 : FIN = finances internes (socle), FONDS = recherche de financements (structurant).
SELECT pg_temp.ok('chantiers FIN et FONDS', (SELECT string_agg(ref || '→' || classe, ',' ORDER BY ref) FROM classes_correspondances
  WHERE type = 'chantier' AND ref IN ('FIN', 'FONDS')), 'FIN→socle,FONDS→structurant');
SELECT pg_temp.ok('familles du Pilote 3/3 pour FIN et FONDS', (SELECT string_agg(ref || '→' || famille, ',' ORDER BY ref) FROM pilote_classement
  WHERE source = 'pilote-33' AND type = 'chantier' AND ref IN ('FIN', 'FONDS')), 'FIN→socle-finances,FONDS→socle-instruments');

-- 6. Remplacer les classes depuis communaute.yaml (serveur seulement) ; une classe disparue libère les projets.
SELECT pg_temp.ok('régler les classes : navigateur refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.regler_classes_quete('{"classes": {}}')::text$q$), 'refusé');
SELECT pg_temp.ok('régler les classes : serveur', pg_temp.en('service_role', NULL, $q$SELECT public.regler_classes_quete(
  '{"classes": {"mission": {"libelle": "Missions", "sensibilite": "semi_sensible", "visibilite_ctg": "membres", "ordre": 1},
                "groupe_travail": {"libelle": "GT", "sensibilite": "transparent", "visibilite_ctg": "publique", "quete_longue": true, "ordre": 2}},
    "correspondances": {"natures": {"mission": "mission", "groupe_travail": "groupe_travail", "projet": "aucune"},
                        "familles": {"gt-pistes": "aucune"}}}')::text$q$), '∅');
SELECT pg_temp.ok('classes remplacées', (SELECT string_agg(code, ',' ORDER BY ordre) FROM classes_quete), 'mission,groupe_travail');
SELECT pg_temp.ok('classe disparue : retour à la correspondance', (SELECT COALESCE(classe, '∅') FROM projets WHERE id = '77777777-0000-0000-0000-0000000000a2')
  || ' ' || pg_temp.cl('77777777-0000-0000-0000-0000000000a2'), '∅ aucune');
SELECT pg_temp.ok('nature projet → aucune', pg_temp.cl('77777777-0000-0000-0000-0000000000a3'), 'aucune');
