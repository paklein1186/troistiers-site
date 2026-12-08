-- Retour en arrière de 20261210120000_gestes_quete.sql : rétablir decider_evolution et evolution_json de
-- 20261210110000_evolutions_pilote.sql (les recopier depuis ce fichier), puis :
DROP FUNCTION IF EXISTS public.rappels_a_valider();
DROP FUNCTION IF EXISTS public.noter_evolution_ctg(uuid, text);
DROP FUNCTION IF EXISTS public.geste_quete(uuid, text, text, uuid);
ALTER TABLE public.evolutions_projet DROP COLUMN IF EXISTS besoin_id, DROP COLUMN IF EXISTS ctg_erreur, DROP COLUMN IF EXISTS ctg_envoye_le;
-- quete_active_du_projet est encore lue par evolutions_projet : la retirer après avoir rétabli celle-ci.
