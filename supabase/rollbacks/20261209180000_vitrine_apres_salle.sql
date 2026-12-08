-- Retour en arrière : la vitrine montre de nouveau toutes les missions du Pilote (définition du 26/11).
CREATE OR REPLACE FUNCTION public.brouillons_a_valider(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', p.id, 'titre', p.titre, 'resume', p.resume_public, 'enjeux', p.enjeux,
           'resume_valide', p.resume_valide, 'enjeux_valide', p.enjeux_valide,
           'famille', (SELECT f.libelle FROM public.pilote_familles f
                       WHERE p.parent_id IS NOT NULL AND p.source_pilote IS NOT NULL
                         AND f.code = public.famille_mission(p.source_pilote, p)),
           'ordre', (SELECT f.ordre FROM public.pilote_familles f
                     WHERE p.parent_id IS NOT NULL AND p.source_pilote IS NOT NULL
                       AND f.code = public.famille_mission(p.source_pilote, p)),
           'lead', public.lead_projet(p))
         ORDER BY p.titre), '[]'::jsonb)
  FROM public.projets p
  WHERE ((p.resume_public IS NOT NULL AND NOT p.resume_valide) OR (p.enjeux IS NOT NULL AND NOT p.enjeux_valide))
    AND (public.niveau_reseau(public.acteur(p_acteur)) >= 5 OR public.a_droit(public.acteur(p_acteur), p.id, 'fixer_sensibilite'));
$$;
DROP FUNCTION IF EXISTS public.mission_qualifiee(public.projets);
