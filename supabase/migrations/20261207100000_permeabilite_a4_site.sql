-- Perméabilité Pilote ↔ base ↔ ChangeTheGame, étape 4 : ce que le site montre (décision de PA du 4/12).
--   - la classe de quête de chaque projet visible (filtre de /membre/projets) ;
--   - le résumé de la semaine d'une quête, filtré par le niveau de la personne (resume_quete) ;
--   - le fil « Mes quêtes » de /membre (mes_quetes).
-- Le niveau d'une personne sur une quête : son rang au registre du projet (suivi 2, contributeur 3, équipe 4, lead 5),
-- son niveau sur le projet s'il est d'équipe (N4+), la coordination (N5). Chaque événement reçu de ChangeTheGame porte le
-- niveau à partir duquel il se lit (étape 3) ; rien en dessous de « suivi ».
-- Retour en arrière : supabase/rollbacks/20261207100000_permeabilite_a4_site.sql

CREATE FUNCTION public.rang_quete(p_personne uuid, p_projet uuid)
RETURNS int LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN p_personne IS NULL THEN 0 ELSE GREATEST(
    COALESCE((SELECT max(public.rang_registre(r.niveau)) FROM public.registre_projet(p_projet) r WHERE r.personne_id = p_personne), 0),
    CASE WHEN public.niveau_projet(p_personne, p_projet) >= 4 THEN public.niveau_projet(p_personne, p_projet) ELSE 0 END) END;
$$;

-- Liste des projets visibles, avec leur classe de quête.
CREATE OR REPLACE FUNCTION public.projets_visibles(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(v ORDER BY v->>'titre'), '[]'::jsonb)
  FROM (SELECT public.vue_projet(p.id, public.niveau_projet(public.acteur(p_acteur), p.id))
               || jsonb_build_object('classe', (SELECT jsonb_build_object('code', c.code, 'libelle', c.libelle, 'ordre', c.ordre)
                                                FROM public.classes_quete c WHERE c.code = public.classe_projet(p))) v
        FROM public.projets p) s
  WHERE v ->> 'id' IS NOT NULL;
$$;

-- Résumé des derniers jours d'une quête, pour la personne connectée. NULL : pas de quête, ou personne pas au registre.
CREATE FUNCTION public.resume_quete(p_projet uuid, p_acteur uuid DEFAULT NULL, p_jours int DEFAULT 7)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH a AS (SELECT public.acteur(p_acteur) AS id),
  p AS (SELECT pr.id, pr.ctg_quete_id, public.rang_quete(a.id, pr.id) AS rang, now() - make_interval(days => LEAST(GREATEST(p_jours, 1), 92)) AS depuis
        FROM public.projets pr, a WHERE pr.id = p_projet AND pr.ctg_quete_id IS NOT NULL),
  e AS (SELECT ev.* FROM public.evenements_ctg ev, p
        WHERE ev.projet_id = p.id AND ev.quand >= p.depuis AND public.rang_registre(ev.niveau) <= p.rang)
  SELECT jsonb_build_object(
    'quete', p.ctg_quete_id, 'rang', p.rang, 'depuis', p.depuis,
    'compteurs', COALESCE((SELECT jsonb_object_agg(type, n) FROM (SELECT type, count(*) n FROM e GROUP BY type) c), '{}'::jsonb),
    'heures', CASE WHEN p.rang >= 3 THEN (SELECT COALESCE(sum(h.heures), 0) FROM public.heures_taches h JOIN public.taches t ON t.id = h.tache_id
                                           WHERE t.projet_id = p.id AND h.cree_le >= p.depuis) END,
    'evenements', COALESCE((SELECT jsonb_agg(jsonb_build_object('type', e.type, 'titre', e.titre, 'auteur', e.auteur_nom,
                                                                'quand', e.quand, 'details', e.details) ORDER BY e.quand DESC)
                            FROM (SELECT * FROM e ORDER BY quand DESC LIMIT 30) e), '[]'::jsonb))
  FROM p WHERE p.rang >= 2;
$$;

-- « Mes quêtes » : les projets reliés à une quête où la personne est au registre, les plus actifs d'abord.
CREATE FUNCTION public.mes_quetes(p_acteur uuid DEFAULT NULL, p_jours int DEFAULT 7)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH a AS (SELECT public.acteur(p_acteur) AS id),
  q AS (SELECT pr.id, pr.titre, pr.ctg_quete_id, public.rang_quete(a.id, pr.id) AS rang,
               (SELECT c.libelle FROM public.classes_quete c WHERE c.code = public.classe_projet(pr)) AS classe
        FROM public.projets pr, a
        WHERE a.id IS NOT NULL AND pr.ctg_quete_id IS NOT NULL AND pr.etape NOT IN ('abandonne')),
  v AS (SELECT q.*,
          (SELECT count(*) FROM public.evenements_ctg ev WHERE ev.projet_id = q.id AND public.rang_registre(ev.niveau) <= q.rang
             AND ev.quand >= now() - make_interval(days => LEAST(GREATEST(p_jours, 1), 92))) AS nouveautes,
          (SELECT max(ev.quand) FROM public.evenements_ctg ev WHERE ev.projet_id = q.id AND public.rang_registre(ev.niveau) <= q.rang) AS dernier
        FROM q WHERE q.rang >= 2)
  SELECT COALESCE(jsonb_agg(jsonb_build_object('projet', v.id, 'titre', v.titre, 'quete', v.ctg_quete_id, 'classe', v.classe,
                                               'niveau', CASE v.rang WHEN 2 THEN 'suivi' WHEN 3 THEN 'contributeur' WHEN 4 THEN 'equipe' ELSE 'lead' END,
                                               'nouveautes', v.nouveautes, 'dernier', v.dernier)
                            ORDER BY v.nouveautes DESC, v.dernier DESC NULLS LAST, v.titre), '[]'::jsonb)
  FROM v;
$$;

REVOKE ALL ON FUNCTION public.rang_quete(uuid, uuid), public.resume_quete(uuid, uuid, int), public.mes_quetes(uuid, int)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rang_quete(uuid, uuid), public.resume_quete(uuid, uuid, int), public.mes_quetes(uuid, int) TO service_role;
