-- Remise à zéro de l'import du Pilote 3/3 : RETOUR EN ARRIÈRE (seulement si on veut revenir à l'état d'avant l'étape 2).
-- Efface ce qui a été réimporté depuis, puis remet tout ce qui avait été sauvegardé, avec les mêmes identifiants
-- (adresses des fiches, liens aux quêtes, badges, retours). La sauvegarde est gardée : 4-supprimer-sauvegarde.sql.
BEGIN;
SELECT set_config('tt.import', 'oui', true);
DELETE FROM public.badge_attributions WHERE portee_type = 'projet'
  AND portee_id IN (SELECT id FROM public.projets WHERE source_pilote = 'pilote-33');
DELETE FROM public.pilote_historique WHERE source = 'pilote-33';
DELETE FROM public.pilote_suppressions WHERE source = 'pilote-33';
DELETE FROM public.pilote_complements WHERE source = 'pilote-33';
DELETE FROM public.projets WHERE source_pilote = 'pilote-33';

INSERT INTO public.projets OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.projets ON CONFLICT DO NOTHING;
INSERT INTO public.taches OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.taches ON CONFLICT DO NOTHING;
INSERT INTO public.sous_taches OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.sous_taches ON CONFLICT DO NOTHING;
INSERT INTO public.elements OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.elements ON CONFLICT DO NOTHING;
INSERT INTO public.rendus OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.rendus ON CONFLICT DO NOTHING;
INSERT INTO public.acces_anciens OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.acces_anciens ON CONFLICT DO NOTHING;
INSERT INTO public.documents OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.documents ON CONFLICT DO NOTHING;
INSERT INTO public.historique_etapes OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.historique_etapes ON CONFLICT DO NOTHING;
INSERT INTO public.revue OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.revue ON CONFLICT DO NOTHING;
INSERT INTO public.pilote_historique OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.pilote_historique ON CONFLICT DO NOTHING;
INSERT INTO public.pilote_retours OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.pilote_retours ON CONFLICT DO NOTHING;
INSERT INTO public.pilote_suppressions OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.pilote_suppressions ON CONFLICT DO NOTHING;
INSERT INTO public.pilote_complements OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.pilote_complements ON CONFLICT DO NOTHING;
INSERT INTO public.nouvelles_quete OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.nouvelles_quete ON CONFLICT DO NOTHING;
INSERT INTO public.besoins_projet OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.besoins_projet ON CONFLICT DO NOTHING;
INSERT INTO public.projet_registre OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.projet_registre ON CONFLICT DO NOTHING;
INSERT INTO public.projet_entites OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.projet_entites ON CONFLICT DO NOTHING;
INSERT INTO public.evenements_ctg OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.evenements_ctg ON CONFLICT DO NOTHING;
INSERT INTO public.taches_ctg OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.taches_ctg ON CONFLICT DO NOTHING;
INSERT INTO public.heures_taches OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.heures_taches ON CONFLICT DO NOTHING;
INSERT INTO public.badge_attributions OVERRIDING SYSTEM VALUE SELECT * FROM sauvegarde_pilote_33.badge_attributions ON CONFLICT DO NOTHING;
UPDATE public.chantiers c SET projet_id = l.projet_id FROM sauvegarde_pilote_33.chantiers_lies l
  WHERE c.id = l.chantier_id AND c.projet_id IS NULL;
SELECT set_config('tt.import', '', true);
INSERT INTO public.journal (acteur, acteur_type, action, objet_type, objet_id, avant, apres)
VALUES (NULL, 'humain', 'pilote_restaure', 'pilote', 'pilote-33', NULL, jsonb_build_object('depuis', 'sauvegarde_pilote_33'));

SELECT 'restauré · projets' AS quoi, count(*) AS n FROM public.projets WHERE source_pilote = 'pilote-33'
UNION ALL SELECT 'restauré · tâches', count(*) FROM public.taches WHERE id IN (SELECT id FROM sauvegarde_pilote_33.ids_taches)
UNION ALL SELECT 'attendu · projets', count(*) FROM sauvegarde_pilote_33.projets
UNION ALL SELECT 'attendu · tâches', count(*) FROM sauvegarde_pilote_33.taches;
COMMIT;
