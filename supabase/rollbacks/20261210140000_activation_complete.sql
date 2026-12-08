-- Retour en arrière de 20261210140000_activation_complete.sql : rétablir activation_quete de
-- 20261210130000_activation_referent.sql (la recopier), puis :
DROP FUNCTION IF EXISTS public.noter_versement_ctg(uuid, text);
ALTER TABLE public.chantiers DROP COLUMN IF EXISTS ctg_liens_verses_le, DROP COLUMN IF EXISTS ctg_cadre_verse_le;
