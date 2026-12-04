-- Retour en arrière de 20261204100000_permeabilite_a1_base.sql (perméabilité, étape 1).
-- Attention : le registre des personnes, les entités liées, les heures déclarées et les classes réglées à la main
-- sont effacés. La visibilité des tâches survit dans ouverte_contribution (les deux disaient la même chose).
BEGIN;
DROP FUNCTION IF EXISTS public.heures_projet(uuid);
DROP FUNCTION IF EXISTS public.declarer_heures(uuid, numeric, date, text, uuid, text, text, uuid);
DROP TABLE IF EXISTS public.heures_taches;
DROP FUNCTION IF EXISTS public.lier_entite(uuid, text, text, text, text, boolean, uuid);
DROP TABLE IF EXISTS public.projet_entites;
DROP FUNCTION IF EXISTS public.regler_registre(uuid, uuid, text, timestamptz, text, uuid);
DROP FUNCTION IF EXISTS public.registre_projet(uuid);
DROP FUNCTION IF EXISTS public.rang_registre(text);
DROP TABLE IF EXISTS public.projet_registre;
DROP FUNCTION IF EXISTS public.regler_visibilite_tache(uuid, text, uuid);
DROP TRIGGER IF EXISTS taches_visibilite ON public.taches;
DROP FUNCTION IF EXISTS public.accorder_visibilite_tache();
ALTER TABLE public.taches DROP COLUMN IF EXISTS visibilite;
DROP FUNCTION IF EXISTS public.regler_classe(uuid, text, uuid);
DROP FUNCTION IF EXISTS public.classe_projet(public.projets);
DROP FUNCTION IF EXISTS public.chantier_projet(public.projets);
ALTER TABLE public.projets DROP COLUMN IF EXISTS classe;
DROP FUNCTION IF EXISTS public.regler_classes_quete(jsonb);
DROP TABLE IF EXISTS public.classes_correspondances;
DROP TABLE IF EXISTS public.classes_quete;
DELETE FROM public.pilote_classement WHERE source = 'pilote-33' AND type = 'chantier' AND ref = 'FONDS';
UPDATE public.pilote_classement SET famille = 'socle-instruments' WHERE source = 'pilote-33' AND type = 'chantier' AND ref = 'FIN';
COMMIT;
