-- Base Trois-Tiers — vitrine publique des projets (décision de PA du 9/12/2026, option « projets validés seuls »).
--
-- projets_visibles renvoie aussi le chantier du projet (type du handbook et statut) : la page /projets ne montre que les
-- projets qualifiés par la coordination (qualifié, en sommeil ou clos), rangés par type ; un champ encore dans la salle
-- d'attente n'y apparaît pas. Les quêtes de la guilde non reliées ne sont plus mêlées aux projets (elles attendent dans
-- la salle). Rien d'autre ne change : le gradient de vue_projet décide toujours de ce que chacun voit.

CREATE OR REPLACE FUNCTION public.projets_visibles(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(v ORDER BY v->>'titre'), '[]'::jsonb)
  FROM (SELECT public.vue_projet(p.id, public.niveau_projet(public.acteur(p_acteur), p.id))
               || jsonb_build_object(
                    'classe', (SELECT jsonb_build_object('code', c.code, 'libelle', c.libelle, 'ordre', c.ordre)
                               FROM public.classes_quete c WHERE c.code = public.classe_projet(p)),
                    'etat_chantier', (SELECT jsonb_build_object('type', ch.type, 'statut', ch.statut)
                                 FROM public.chantiers ch WHERE ch.projet_id = p.id AND ch.statut <> 'ecarte'
                                 ORDER BY ch.cree_le DESC LIMIT 1)) v
        FROM public.projets p) s
  WHERE v ->> 'id' IS NOT NULL;
$$;
