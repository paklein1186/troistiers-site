-- Retour en arrière de 20261209150000_champs_salle.sql (les signaux déjà captés restent ; on peut les effacer à part :
-- DELETE FROM public.signaux WHERE provenance = 'pilote' AND statut = 'en_attente';).
DROP FUNCTION IF EXISTS public.champs_ecartes(uuid);
DROP FUNCTION IF EXISTS public.reprendre_champ(uuid, uuid);
DROP FUNCTION IF EXISTS public.qualifier_champ(uuid, text, text, text, uuid);
DROP FUNCTION IF EXISTS public.nb_champs(uuid);
DROP FUNCTION IF EXISTS public.salle_champs(uuid);
DROP FUNCTION IF EXISTS public.capter_missions_pilote(uuid);
DROP FUNCTION IF EXISTS public.type_depuis_famille(text);
