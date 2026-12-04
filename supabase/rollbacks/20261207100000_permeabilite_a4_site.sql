-- Retour en arrière de 20261207100000_permeabilite_a4_site.sql (perméabilité, étape 4). Rien n'est effacé dans les données.
BEGIN;
DROP FUNCTION IF EXISTS public.mes_quetes(uuid, int);
DROP FUNCTION IF EXISTS public.resume_quete(uuid, uuid, int);
DROP FUNCTION IF EXISTS public.rang_quete(uuid, uuid);
CREATE OR REPLACE FUNCTION public.projets_visibles(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(v ORDER BY v->>'titre'), '[]'::jsonb)
  FROM (SELECT public.vue_projet(p.id, public.niveau_projet(public.acteur(p_acteur), p.id)) v FROM public.projets p) s
  WHERE v IS NOT NULL;
$$;
COMMIT;
