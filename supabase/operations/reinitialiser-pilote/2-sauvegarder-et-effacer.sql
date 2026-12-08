-- Remise à zéro de l'import du Pilote 3/3 (décision de PA du 8/12, option C). Étape 2 sur 3 : SAUVEGARDER PUIS EFFACER.
-- Tout ce qui est effacé est d'abord copié dans le schéma « sauvegarde_pilote_33 » (invisible du site et de l'API).
-- Une seule transaction : si une étape échoue, rien n'est effacé. Le script refuse de tourner deux fois (la sauvegarde
-- existante n'est jamais écrasée) : pour recommencer, restaurer (3-restaurer.sql) ou supprimer la sauvegarde d'abord.
-- Ensuite : sur le site, Espace membre › Coordination › Pilote 3/3, bouton « Synchroniser » (réimport complet).
BEGIN;

-- 0. Garde-fou : la liste des tables liées aux projets et aux tâches doit être celle que ce script connaît.
DO $$
DECLARE inconnues text;
BEGIN
  SELECT string_agg(DISTINCT c.conrelid::regclass::text, ', ') INTO inconnues
  FROM pg_constraint c
  WHERE c.contype = 'f' AND c.confrelid IN ('public.projets'::regclass, 'public.taches'::regclass, 'public.elements'::regclass)
    AND c.conrelid::regclass::text NOT IN ('projets', 'taches', 'sous_taches', 'elements', 'rendus', 'acces_anciens', 'documents',
      'historique_etapes', 'revue', 'pilote_historique', 'pilote_retours', 'pilote_suppressions', 'nouvelles_quete',
      'besoins_projet', 'projet_registre', 'projet_entites', 'evenements_ctg', 'taches_ctg', 'heures_taches',
      'pilote_complements', 'chantiers');
  IF inconnues IS NOT NULL THEN
    RAISE EXCEPTION 'Table(s) liée(s) aux projets inconnue(s) de ce script : %. Rien n''a été fait.', inconnues;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.projets WHERE source_pilote = 'pilote-33') THEN
    RAISE EXCEPTION 'Aucun projet importé du Pilote 3/3 : rien à faire.';
  END IF;
END $$;

-- 1. Sauvegarde (échoue si elle existe déjà).
CREATE SCHEMA sauvegarde_pilote_33;
REVOKE ALL ON SCHEMA sauvegarde_pilote_33 FROM PUBLIC;
CREATE TABLE sauvegarde_pilote_33.ids_projets AS SELECT id FROM public.projets WHERE source_pilote = 'pilote-33';
CREATE TABLE sauvegarde_pilote_33.ids_taches AS SELECT id FROM public.taches WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.ids_elements AS SELECT id FROM public.elements WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.projets AS SELECT * FROM public.projets WHERE id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.taches AS SELECT * FROM public.taches WHERE id IN (SELECT id FROM sauvegarde_pilote_33.ids_taches);
CREATE TABLE sauvegarde_pilote_33.sous_taches AS SELECT * FROM public.sous_taches WHERE tache_id IN (SELECT id FROM sauvegarde_pilote_33.ids_taches);
CREATE TABLE sauvegarde_pilote_33.elements AS SELECT * FROM public.elements WHERE id IN (SELECT id FROM sauvegarde_pilote_33.ids_elements);
CREATE TABLE sauvegarde_pilote_33.rendus AS SELECT * FROM public.rendus WHERE element_id IN (SELECT id FROM sauvegarde_pilote_33.ids_elements);
CREATE TABLE sauvegarde_pilote_33.acces_anciens AS SELECT * FROM public.acces_anciens WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.documents AS SELECT * FROM public.documents WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.historique_etapes AS SELECT * FROM public.historique_etapes WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.revue AS SELECT * FROM public.revue WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.pilote_historique AS SELECT * FROM public.pilote_historique WHERE source = 'pilote-33' OR projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.pilote_retours AS SELECT * FROM public.pilote_retours WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.pilote_suppressions AS SELECT * FROM public.pilote_suppressions WHERE source = 'pilote-33';
CREATE TABLE sauvegarde_pilote_33.pilote_complements AS SELECT * FROM public.pilote_complements WHERE source = 'pilote-33';
CREATE TABLE sauvegarde_pilote_33.nouvelles_quete AS SELECT * FROM public.nouvelles_quete WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.besoins_projet AS SELECT * FROM public.besoins_projet WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.projet_registre AS SELECT * FROM public.projet_registre WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.projet_entites AS SELECT * FROM public.projet_entites WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.evenements_ctg AS SELECT * FROM public.evenements_ctg WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.taches_ctg AS SELECT * FROM public.taches_ctg WHERE tache_id IN (SELECT id FROM sauvegarde_pilote_33.ids_taches);
CREATE TABLE sauvegarde_pilote_33.heures_taches AS SELECT * FROM public.heures_taches WHERE tache_id IN (SELECT id FROM sauvegarde_pilote_33.ids_taches);
CREATE TABLE sauvegarde_pilote_33.badge_attributions AS SELECT * FROM public.badge_attributions
  WHERE portee_type = 'projet' AND portee_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.chantiers_lies AS SELECT id AS chantier_id, projet_id FROM public.chantiers
  WHERE projet_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
CREATE TABLE sauvegarde_pilote_33.fait_le AS SELECT now() AS le, current_user AS par;

-- 2. Effacement (la copie du Pilote est en lecture seule hors import : on se déclare en import le temps de la transaction).
SELECT set_config('tt.import', 'oui', true);
DELETE FROM public.badge_attributions WHERE portee_type = 'projet' AND portee_id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);
DELETE FROM public.pilote_historique WHERE source = 'pilote-33';
DELETE FROM public.pilote_suppressions WHERE source = 'pilote-33';
DELETE FROM public.pilote_complements WHERE source = 'pilote-33';
DELETE FROM public.projets WHERE id IN (SELECT id FROM sauvegarde_pilote_33.ids_projets);   -- emporte tâches, sous-tâches, etc.
SELECT set_config('tt.import', '', true);
INSERT INTO public.journal (acteur, acteur_type, action, objet_type, objet_id, avant, apres)
SELECT NULL, 'humain', 'pilote_reinitialise', 'pilote', 'pilote-33',
       jsonb_build_object('projets', (SELECT count(*) FROM sauvegarde_pilote_33.projets), 'taches', (SELECT count(*) FROM sauvegarde_pilote_33.taches)),
       jsonb_build_object('sauvegarde', 'sauvegarde_pilote_33');

-- 3. Bilan : la sauvegarde et ce qui reste (doit être 0).
SELECT 'sauvegardé · projets' AS quoi, count(*) AS n FROM sauvegarde_pilote_33.projets
UNION ALL SELECT 'sauvegardé · tâches', count(*) FROM sauvegarde_pilote_33.taches
UNION ALL SELECT 'sauvegardé · sous-tâches', count(*) FROM sauvegarde_pilote_33.sous_taches
UNION ALL SELECT 'restant dans la base · projets du Pilote 3/3', count(*) FROM public.projets WHERE source_pilote = 'pilote-33';
COMMIT;
