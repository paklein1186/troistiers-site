-- Vitrine à valider après la salle d'attente (remarque de PA du 8/12) : une mission du Pilote n'apparaît dans les
-- brouillons à valider qu'une fois devenue un projet dans la salle d'attente des Champs (chantier qualifié relié à la
-- mission). Les autres projets de la base (proposés sur le site, accueillis de ChangeTheGame) ne changent pas.
-- Les premiers jets continuent d'être rédigés pour toutes les missions : ils sont prêts quand le champ devient projet.
CREATE OR REPLACE FUNCTION public.mission_qualifiee(p public.projets)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.source_pilote IS NULL OR p.parent_id IS NULL
      OR EXISTS (SELECT 1 FROM public.chantiers c WHERE c.projet_id = p.id AND c.statut IN ('qualifie', 'en_sommeil'));
$$;
REVOKE ALL ON FUNCTION public.mission_qualifiee(public.projets) FROM PUBLIC, anon;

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
    AND public.mission_qualifiee(p)
    AND (public.niveau_reseau(public.acteur(p_acteur)) >= 5 OR public.a_droit(public.acteur(p_acteur), p.id, 'fixer_sensibilite'));
$$;
