-- Retour en arrière de 20261210100000_activation_quete.sql (les quêtes créées restent reliées).
DROP FUNCTION IF EXISTS public.enregistrer_activation_quete(uuid, uuid, uuid[], uuid[], uuid);
DROP FUNCTION IF EXISTS public.activation_quete(uuid, uuid);
ALTER TABLE public.chantiers DROP COLUMN IF EXISTS active_par, DROP COLUMN IF EXISTS active_le;
ALTER TABLE public.besoins_projet DROP COLUMN IF EXISTS verse_ctg_le;
