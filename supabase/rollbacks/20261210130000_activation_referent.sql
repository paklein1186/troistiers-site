-- Retour en arrière de 20261210130000_activation_referent.sql : rétablir activation_quete et enregistrer_activation_quete
-- de 20261210100000_activation_quete.sql et quete_active_du_projet de 20261210120000_gestes_quete.sql (les recopier), puis :
DROP FUNCTION IF EXISTS public.quetes_activees(uuid);
DROP FUNCTION IF EXISTS public.coordination_a_prevenir();
DROP FUNCTION IF EXISTS public.veto_quete(uuid, text, text, uuid);
DROP FUNCTION IF EXISTS public.qui_active_quete(uuid, uuid);
ALTER TABLE public.chantiers DROP COLUMN IF EXISTS quete_veto_motif, DROP COLUMN IF EXISTS quete_veto_par,
  DROP COLUMN IF EXISTS quete_veto_le, DROP COLUMN IF EXISTS quete_veto, DROP COLUMN IF EXISTS active_comme;
