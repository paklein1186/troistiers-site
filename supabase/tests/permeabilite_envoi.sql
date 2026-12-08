-- Perméabilité, étape 2 : ce que la base laisse partir vers la quête d'un projet (contenu_ctg) et la mémoire des envois.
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

SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coord', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000c3', 'ref@ex.org', 'Ref', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000b2', 'adh@ex.org', 'Adh', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000d4', 'autre@ex.org', 'Autre', 'adherent', NULL);
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;

-- P1 : mission transparente reliée par la publication automatique. P2 : sensible (jamais). P3 : reliée à la main.
INSERT INTO projets (id, nature, titre, sensibilite, etape, resume_public, resume_valide, ctg_quete_id, ctg_publie_le) VALUES
  ('66666666-0000-0000-0000-000000000001', 'mission', 'Journée', 'transparent', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000001', now()),
  ('66666666-0000-0000-0000-000000000002', 'projet', 'Budget', 'sensible', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000002', now()),
  ('66666666-0000-0000-0000-000000000003', 'mission', 'À la main', 'transparent', 'deploiement', 'R', true, 'aaaaaaaa-0000-0000-0000-000000000003', now());
SET tt.publication_auto = 'on';
UPDATE projets SET ctg_lien_auto = true WHERE id IN ('66666666-0000-0000-0000-000000000001', '66666666-0000-0000-0000-000000000002');
RESET tt.publication_auto;
INSERT INTO badge_attributions (personne_id, badge_code, source, portee_type, portee_id) VALUES
  ('00000000-0000-0000-0000-0000000000c3', 'referent_mission', 'manuel', 'projet', '66666666-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-0000000000d4', 'membre_equipe', 'changethegame', 'projet', '66666666-0000-0000-0000-000000000001') ON CONFLICT DO NOTHING;
INSERT INTO taches (id, projet_id, titre, provenance, echeance, ouverte_contribution, responsable, responsables, absence) VALUES
  ('77777777-0000-0000-0000-000000000002', '66666666-0000-0000-0000-000000000001', 'Atelier', 'site', '2099-01-10', true,
   '00000000-0000-0000-0000-0000000000c3', '{00000000-0000-0000-0000-0000000000c3,00000000-0000-0000-0000-0000000000ff}', false),
  ('77777777-0000-0000-0000-000000000001', '66666666-0000-0000-0000-000000000001', 'Devis', 'site', '2099-01-05', false, NULL, '{}', false),
  ('77777777-0000-0000-0000-000000000003', '66666666-0000-0000-0000-000000000001', 'Congé', 'site', NULL, false, NULL, '{}', true);
UPDATE taches SET notes = 'note interne' WHERE id = '77777777-0000-0000-0000-000000000001';

SELECT pg_temp.ok('projet sensible : rien ne part', COALESCE(pg_temp.c('66666666-0000-0000-0000-000000000002')::text, '∅'), '∅');
SELECT pg_temp.ok('relié à la main : rien ne part', COALESCE(pg_temp.c('66666666-0000-0000-0000-000000000003')::text, '∅'), '∅');
SELECT pg_temp.ok('liste des projets à envoyer', public.projets_contenu_ctg()::text, '["66666666-0000-0000-0000-000000000001"]');
SELECT pg_temp.ok('quête et classe (code ChangeTheGame)', (SELECT (c ->> 'quete') || ' ' || (c ->> 'classe') FROM pg_temp.c('66666666-0000-0000-0000-000000000001') c),
  'aaaaaaaa-0000-0000-0000-000000000001 missions');
SELECT pg_temp.ok('tâches dans l''ordre des échéances, sans les absences', (SELECT string_agg((t ->> 'ordre') || ':' || (t ->> 'titre') || ':' || (t ->> 'visibilite') || ':' || (t ->> 'statut'), ',')
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches') t), '1:Devis:interne:TODO,2:Atelier:ouverte:TODO');
SELECT pg_temp.ok('champs d''une tâche : jamais les notes', (SELECT string_agg(k, ',' ORDER BY k)
  FROM jsonb_object_keys(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches' -> 0) k), 'assignes,echeance,id,ordre,statut,titre,visibilite');
SELECT pg_temp.ok('responsables connus de la base seulement', (pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches' -> 1 -> 'assignes')::text,
  '["00000000-0000-0000-0000-0000000000c3"]');
SELECT pg_temp.ok('registre sans ce qui vient de ChangeTheGame', (SELECT string_agg((r ->> 'profil_id') || '=' || (r ->> 'niveau'), ',')
  FROM jsonb_array_elements(pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'registre') r), '00000000-0000-0000-0000-0000000000c3=lead');

-- Mémoire de l'envoi, puis une personne qui sort du registre et une tâche effacée.
SET ROLE service_role;
SELECT public.regler_registre('66666666-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', 'suivi', NULL, 'site', '00000000-0000-0000-0000-0000000000a1');
RESET ROLE;
SELECT pg_temp.ok('noter l''envoi : navigateur refusé', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.noter_contenu_ctg('66666666-0000-0000-0000-000000000001', 'e1', '{}', '{}')::text$q$), 'refusé');
SELECT pg_temp.ok('noter l''envoi : serveur', pg_temp.en('service_role', NULL, $q$SELECT public.noter_contenu_ctg('66666666-0000-0000-0000-000000000001', 'e1',
  '{00000000-0000-0000-0000-0000000000b2,00000000-0000-0000-0000-0000000000c3}',
  '{77777777-0000-0000-0000-000000000001,77777777-0000-0000-0000-000000000002}')::text$q$), '∅');
SELECT pg_temp.ok('empreinte gardée', pg_temp.c('66666666-0000-0000-0000-000000000001') ->> 'empreinte', 'e1');
SET ROLE service_role;
SELECT public.regler_registre('66666666-0000-0000-0000-000000000001', '00000000-0000-0000-0000-0000000000b2', NULL, NULL, 'site', '00000000-0000-0000-0000-0000000000a1');
RESET ROLE;
SELECT pg_temp.ok('personne sortie : à retirer chez ChangeTheGame', (pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'retires')::text,
  '["00000000-0000-0000-0000-0000000000b2"]');
UPDATE taches SET statut = 'fait' WHERE id = '77777777-0000-0000-0000-000000000002';
DELETE FROM taches WHERE id = '77777777-0000-0000-0000-000000000001';
SELECT pg_temp.ok('tâche effacée : à retirer chez ChangeTheGame', (pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches_retirees')::text,
  '["77777777-0000-0000-0000-000000000001"]');
SELECT pg_temp.ok('statut fait : DONE chez ChangeTheGame', pg_temp.c('66666666-0000-0000-0000-000000000001') -> 'taches' -> 0 ->> 'statut', 'DONE');
SELECT pg_temp.en('service_role', NULL, $q$SELECT public.noter_contenu_ctg('66666666-0000-0000-0000-000000000001', 'e2', NULL, NULL, 'CTG 500')::text$q$);
SELECT pg_temp.ok('erreur : empreinte, registre et tâches envoyés gardés', '∅'
  || ' ' || (SELECT ctg_contenu_empreinte || ' ' || cardinality(ctg_registre_envoye) || ' ' || cardinality(ctg_taches_envoyees) || ' ' || ctg_contenu_erreur FROM projets WHERE id = '66666666-0000-0000-0000-000000000001'),
  '∅ e1 2 2 CTG 500');
SELECT pg_temp.ok('contenu_ctg fermé au navigateur', pg_temp.en('authenticated', '00000000-0000-0000-0000-0000000000a1',
  $q$SELECT public.contenu_ctg('66666666-0000-0000-0000-000000000001')::text$q$), 'refusé');

-- Classe réglée à la main, et regler_classes_quete garde le code ChangeTheGame.
SET ROLE service_role;
SELECT public.regler_classe('66666666-0000-0000-0000-000000000001', 'groupe_travail', '00000000-0000-0000-0000-0000000000a1');
RESET ROLE;
SELECT pg_temp.ok('classe réglée envoyée', pg_temp.c('66666666-0000-0000-0000-000000000001') ->> 'classe', 'groupe_de_travail');
SET ROLE service_role;
SELECT public.regler_classes_quete('{"classes": {"groupe_travail": {"libelle": "GT", "sensibilite": "transparent", "visibilite_ctg": "publique", "ctg": "gt"}}}');
RESET ROLE;
SELECT pg_temp.ok('code ChangeTheGame relu dans communaute.yaml', pg_temp.c('66666666-0000-0000-0000-000000000001') ->> 'classe', 'gt');
-- Face qui ne peut plus être une quête : rien ne part.
UPDATE projets SET sensibilite = 'sensible' WHERE id = '66666666-0000-0000-0000-000000000001';
SELECT pg_temp.ok('devenu sensible : rien ne part', COALESCE(pg_temp.c('66666666-0000-0000-0000-000000000001')::text, '∅'), '∅');

-- Correctif de l'étape 1 : un appel serveur sans personne identifiée ne passe plus.
SELECT pg_temp.ok('registre sans acteur : refusé', pg_temp.en('service_role', NULL,
  $q$SELECT public.regler_registre('66666666-0000-0000-0000-000000000003', '00000000-0000-0000-0000-0000000000b2', 'equipe')::text$q$), 'refusé');
SELECT pg_temp.ok('heures sans acteur : refusé', pg_temp.en('service_role', NULL,
  $q$SELECT public.declarer_heures('77777777-0000-0000-0000-000000000002', 2)::text$q$), 'refusé');
