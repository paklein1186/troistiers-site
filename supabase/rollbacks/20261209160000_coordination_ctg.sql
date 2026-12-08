-- Retour en arrière de 20261209160000_coordination_ctg.sql : la coordination redevient un badge posé à la main.
DROP TRIGGER IF EXISTS personnes_coordination_ctg ON public.personnes;
DROP FUNCTION IF EXISTS public.recopier_coordination_ctg();
UPDATE public.badge_attributions SET statut = 'expire', fin = now()
WHERE badge_code = 'coordination' AND source = 'changethegame' AND statut = 'actif';
