-- Retour en arrière de 20261209170000_champs_quetes_manuel.sql. qualifier_champ garde sa nouvelle version (compatible :
-- elle relie en plus la quête d'un champ venu de ChangeTheGame) ; les champs déjà reçus de CTG restent dans la salle.
DROP FUNCTION IF EXISTS public.creer_projet_manuel(text, text, text, text, uuid);
DROP FUNCTION IF EXISTS public.rattacher_champ(uuid, uuid, uuid);
DROP FUNCTION IF EXISTS public.capter_quetes_ctg(jsonb, uuid);
