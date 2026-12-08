-- Retour en arrière de 20261210110000_evolutions_pilote.sql (les décisions déjà appliquées restent).
DROP FUNCTION IF EXISTS public.evolutions_a_valider(uuid);
DROP FUNCTION IF EXISTS public.nb_evolutions_a_valider(uuid);
DROP FUNCTION IF EXISTS public.mes_evolutions_a_valider(uuid);
DROP FUNCTION IF EXISTS public.commenter_evolution(uuid, text, uuid);
DROP FUNCTION IF EXISTS public.decider_evolution(uuid, text, text, uuid);
DROP FUNCTION IF EXISTS public.evolutions_projet(uuid, uuid);
DROP FUNCTION IF EXISTS public.evolution_json(public.evolutions_projet);
DROP FUNCTION IF EXISTS public.peut_valider_evolutions(uuid, uuid);
DROP FUNCTION IF EXISTS public.capter_evolutions_pilote();
DROP FUNCTION IF EXISTS public.etat_pilote_projet(uuid);
DROP TABLE IF EXISTS public.evolutions_commentaires;
DROP TABLE IF EXISTS public.evolutions_projet;
DROP TABLE IF EXISTS public.pilote_vus;
