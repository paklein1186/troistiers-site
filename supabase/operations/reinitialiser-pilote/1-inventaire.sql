-- Remise à zéro de l'import du Pilote 3/3 (décision de PA du 8/12, option C). Étape 1 sur 3 : INVENTAIRE.
-- Lecture seule : rien n'est modifié. Montre ce que l'étape 2 sauvegardera puis effacera, et ce qui est gardé.
WITH cible AS (SELECT id FROM public.projets WHERE source_pilote = 'pilote-33'),
     taches_cible AS (SELECT id FROM public.taches WHERE projet_id IN (SELECT id FROM cible))
SELECT quoi, n FROM (VALUES
  (1, 'EFFACÉ (sauvegardé) · projets importés (racine + missions)', (SELECT count(*) FROM cible)),
  (2, 'EFFACÉ (sauvegardé) · tâches', (SELECT count(*) FROM taches_cible)),
  (3, 'EFFACÉ (sauvegardé) · sous-tâches', (SELECT count(*) FROM public.sous_taches WHERE tache_id IN (SELECT id FROM taches_cible))),
  (4, 'PERDU après réimport · résumés publics validés', (SELECT count(*) FROM public.projets WHERE id IN (SELECT id FROM cible) AND resume_valide)),
  (5, 'PERDU après réimport · projets reliés à une quête ChangeTheGame', (SELECT count(*) FROM public.projets WHERE id IN (SELECT id FROM cible) AND ctg_quete_id IS NOT NULL)),
  (6, 'PERDU après réimport · badges posés sur ces projets (référent, équipe…)', (SELECT count(*) FROM public.badge_attributions WHERE portee_type = 'projet' AND portee_id IN (SELECT id FROM cible))),
  (7, 'PERDU après réimport · retours en file (journal des retours)', (SELECT count(*) FROM public.pilote_retours WHERE projet_id IN (SELECT id FROM cible))),
  (8, 'PERDU après réimport · entités liées (lieu, financeur…)', (SELECT count(*) FROM public.projet_entites WHERE projet_id IN (SELECT id FROM cible))),
  (9, 'PERDU après réimport · nouvelles de quête et besoins', (SELECT (SELECT count(*) FROM public.nouvelles_quete WHERE projet_id IN (SELECT id FROM cible))
                                                         + (SELECT count(*) FROM public.besoins_projet WHERE projet_id IN (SELECT id FROM cible)))),
  (10, 'DÉTACHÉ · chantiers qui pointaient vers ces projets', (SELECT count(*) FROM public.chantiers WHERE projet_id IN (SELECT id FROM cible))),
  (11, 'GARDÉ · codes de personnes du Pilote (onglet Identités)', (SELECT count(*) FROM public.alias_personnes WHERE source = 'pilote-33')),
  (12, 'GARDÉ · familles corrigées à la main', (SELECT count(*) FROM public.pilote_classement WHERE source = 'pilote-33')),
  (13, 'GARDÉ · autres projets de la base (hors Pilote 3/3)', (SELECT count(*) FROM public.projets WHERE source_pilote IS DISTINCT FROM 'pilote-33'))
) AS t(ordre, quoi, n) ORDER BY ordre;
