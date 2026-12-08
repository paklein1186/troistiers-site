-- Gestes vers la quête et rappels du lundi (décisions de PA du 8/12 : 1B, 2A, 3A + B ; suite de la file « À valider »).
-- Quand le projet a une quête activée depuis le site, ce qui est validé peut partir sur la quête au nom de la personne
-- (synthèse → mise à jour de la quête, besoin → besoin de la quête, personne → registre) ; le référent ou la
-- coordination peut aussi poster une mise à jour ou un besoin directement. Le site appelle ChangeTheGame ; la base
-- vérifie les droits, garde la trace et ne stocke rien de la quête (une information, une seule base).
-- Rappels : chaque lundi, le site demande à ChangeTheGame de notifier les référent·es (et la coordination pour les
-- projets sans référent·e) qui ont des nouveautés à valider (action notify de guild-quest-sync).

ALTER TABLE public.evolutions_projet ADD COLUMN ctg_envoye_le timestamptz, ADD COLUMN ctg_erreur text,
                                     ADD COLUMN besoin_id uuid REFERENCES public.besoins_projet(id) ON DELETE SET NULL;

-- La quête que le site a créée pour ce projet (activation), seule à recevoir des gestes ; null sinon.
CREATE FUNCTION public.quete_active_du_projet(p_projet uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.ctg_quest_id FROM public.chantiers c
  WHERE c.projet_id = p_projet AND c.active_le IS NOT NULL AND c.ctg_quest_id IS NOT NULL AND c.statut <> 'ecarte'
  ORDER BY c.cree_le DESC LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.evolution_json(ev public.evolutions_projet)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object('id', ev.id, 'type', ev.type, 'avant', ev.avant, 'apres', ev.apres, 'source', ev.source,
    'cible', ev.cible, 'statut', ev.statut, 'texte_final', ev.texte_final, 'cree_le', ev.cree_le, 'decide_le', ev.decide_le,
    'decide_par', (SELECT nom FROM public.personnes WHERE id = ev.decide_par),
    'ctg_envoye_le', ev.ctg_envoye_le, 'ctg_erreur', ev.ctg_erreur,
    'commentaires', COALESCE((SELECT jsonb_agg(jsonb_build_object('auteur', pe.nom, 'texte', k.texte, 'le', k.cree_le) ORDER BY k.cree_le)
                              FROM public.evolutions_commentaires k LEFT JOIN public.personnes pe ON pe.id = k.auteur
                              WHERE k.evolution_id = ev.id), '[]'::jsonb));
$$;

CREATE OR REPLACE FUNCTION public.evolutions_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN NOT public.peut_valider_evolutions(public.acteur(p_acteur), p_projet) THEN NULL ELSE jsonb_build_object(
    'quete', public.quete_active_du_projet(p_projet),
    'en_attente', COALESCE((SELECT jsonb_agg(public.evolution_json(ev) ORDER BY ev.type, ev.cree_le)
                            FROM public.evolutions_projet ev WHERE ev.projet_id = p_projet AND ev.statut = 'en_attente'), '[]'::jsonb),
    'decidees', COALESCE((SELECT jsonb_agg(x ORDER BY x ->> 'decide_le' DESC) FROM (
                            SELECT public.evolution_json(ev) x FROM public.evolutions_projet ev
                            WHERE ev.projet_id = p_projet AND ev.statut IN ('validee', 'ecartee')
                            ORDER BY ev.decide_le DESC LIMIT 20) d), '[]'::jsonb)) END;
$$;

-- Décider renvoie maintenant ce qu'il faut pour le geste vers la quête (projet, type, texte, besoin créé, personne).
DROP FUNCTION public.decider_evolution(uuid, text, text, uuid);
CREATE FUNCTION public.decider_evolution(p_evolution uuid, p_decision text, p_texte text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  ev public.evolutions_projet;
  v_texte text;
  v_chantier uuid;
  v_besoin uuid;
BEGIN
  SELECT * INTO ev FROM public.evolutions_projet WHERE id = p_evolution FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'proposition introuvable' USING ERRCODE = 'check_violation'; END IF;
  IF NOT public.peut_valider_evolutions(v_acteur, ev.projet_id) THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF ev.statut <> 'en_attente' THEN RAISE EXCEPTION 'proposition déjà traitée ou périmée' USING ERRCODE = 'check_violation'; END IF;
  IF p_decision NOT IN ('valider', 'ecarter') THEN RAISE EXCEPTION 'décision inconnue' USING ERRCODE = 'check_violation'; END IF;
  v_texte := COALESCE(nullif(trim(p_texte), ''), ev.apres);
  IF p_decision = 'valider' THEN
    v_chantier := public.chantier_du_projet(ev.projet_id);
    IF ev.type = 'synthese' THEN
      UPDATE public.chantiers SET synthese = left(v_texte, 8000), maj_le = now() WHERE id = v_chantier;
    ELSIF ev.type = 'besoin' THEN
      INSERT INTO public.besoins_projet (projet_id, titre, description, categorie, public, cree_par, maj_par)
      VALUES (ev.projet_id, left(v_texte, 200), 'Repéré par le Pilote dans les demandes de la mission.', 'GENERAL', false, v_acteur, v_acteur)
      RETURNING id INTO v_besoin;
    ELSIF ev.type = 'personne' THEN
      INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_par)
      VALUES (v_chantier, ev.cible::uuid, 'partie_prenante', v_acteur) ON CONFLICT DO NOTHING;
    END IF;
  END IF;
  UPDATE public.evolutions_projet SET statut = CASE p_decision WHEN 'valider' THEN 'validee' ELSE 'ecartee' END,
         texte_final = CASE WHEN p_decision = 'valider' THEN v_texte END, decide_par = v_acteur, decide_le = now(),
         besoin_id = v_besoin
  WHERE id = p_evolution;
  PERFORM public.noter(v_acteur, 'humain', 'evolution_' || p_decision, 'projet', ev.projet_id::text, NULL,
                       jsonb_build_object('type', ev.type, 'apres', ev.apres, 'texte', v_texte));
  RETURN jsonb_build_object('type', ev.type, 'projet', ev.projet_id, 'texte', v_texte, 'besoin', v_besoin, 'cible', ev.cible,
                            'quete', CASE WHEN p_decision = 'valider' THEN public.quete_active_du_projet(ev.projet_id) END);
END;
$$;

-- Avant un geste direct (mise à jour, besoin) : droits et quête active ; la base garde la trace. Renvoie la quête.
CREATE FUNCTION public.geste_quete(p_projet uuid, p_type text, p_texte text, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_quete uuid := public.quete_active_du_projet(p_projet);
BEGIN
  IF NOT public.peut_valider_evolutions(v_acteur, p_projet) THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF v_quete IS NULL THEN RAISE EXCEPTION 'ce projet n''a pas de quête activée depuis le site' USING ERRCODE = 'check_violation'; END IF;
  IF p_type NOT IN ('mise_a_jour', 'besoin') THEN RAISE EXCEPTION 'geste inconnu' USING ERRCODE = 'check_violation'; END IF;
  PERFORM public.noter(v_acteur, 'humain', 'geste_quete_' || p_type, 'projet', p_projet::text, NULL,
                       jsonb_build_object('quete', v_quete, 'texte', left(p_texte, 500)));
  RETURN v_quete;
END;
$$;

-- Le site note l'envoi d'une proposition validée sur la quête (ou l'erreur) ; un besoin versé n'est plus à verser.
CREATE FUNCTION public.noter_evolution_ctg(p_evolution uuid, p_erreur text DEFAULT NULL)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  UPDATE public.besoins_projet b SET verse_ctg_le = now()
  FROM public.evolutions_projet ev WHERE ev.id = p_evolution AND b.id = ev.besoin_id AND p_erreur IS NULL;
  UPDATE public.evolutions_projet SET ctg_envoye_le = CASE WHEN p_erreur IS NULL THEN now() END, ctg_erreur = left(p_erreur, 500)
  WHERE id = p_evolution;
$$;

-- Rappels du lundi : qui a quoi à valider. Référent·e de chaque projet ; sans référent·e, la coordination.
CREATE FUNCTION public.rappels_a_valider()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH attente AS (
    SELECT ev.projet_id, sum(ev.nb)::int AS n, jsonb_object_agg(ev.type, ev.nb) AS types
    FROM (SELECT projet_id, type, count(*) AS nb FROM public.evolutions_projet WHERE statut = 'en_attente' GROUP BY 1, 2) ev
    GROUP BY ev.projet_id),
  destinataires AS (
    SELECT m.personne_id, a.* FROM attente a
    JOIN public.chantiers c ON c.projet_id = a.projet_id AND c.statut = 'qualifie'
    JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.role = 'referent'
    UNION
    SELECT pe.id, a.* FROM attente a, public.personnes pe
    WHERE public.niveau_reseau(pe.id) >= 5 AND NOT EXISTS (
      SELECT 1 FROM public.chantiers c JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.role = 'referent'
      WHERE c.projet_id = a.projet_id))
  SELECT COALESCE(jsonb_agg(jsonb_build_object('profil', d.personne_id, 'coordination', public.niveau_reseau(d.personne_id) >= 5,
                                               'projets', d.projets)), '[]'::jsonb)
  FROM (SELECT personne_id, jsonb_agg(jsonb_build_object('projet', x.projet_id, 'titre', p.titre, 'n', x.n, 'types', x.types)
                                      ORDER BY x.n DESC) AS projets
        FROM destinataires x JOIN public.projets p ON p.id = x.projet_id GROUP BY personne_id) d;
$$;

-- Correctif : la page de la coordination comptait les sortes de nouveautés, pas les nouveautés.
CREATE OR REPLACE FUNCTION public.evolutions_a_valider(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN COALESCE((SELECT jsonb_agg(jsonb_build_object('projet', s.projet_id, 'titre', p.titre, 'n', s.n, 'types', s.types,
                                                       'referent', (SELECT pe.nom FROM public.chantiers c JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.role = 'referent'
                                                                    JOIN public.personnes pe ON pe.id = m.personne_id WHERE c.projet_id = s.projet_id LIMIT 1))
                                    ORDER BY s.n DESC)
    FROM (SELECT projet_id, sum(nb)::int AS n, jsonb_object_agg(type, nb) AS types
          FROM (SELECT projet_id, type, count(*) AS nb FROM public.evolutions_projet WHERE statut = 'en_attente' GROUP BY 1, 2) t
          GROUP BY projet_id) s
    JOIN public.projets p ON p.id = s.projet_id), '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.quete_active_du_projet(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.noter_evolution_ctg(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.rappels_a_valider() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.noter_evolution_ctg(uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.rappels_a_valider() TO service_role;
REVOKE ALL ON FUNCTION public.decider_evolution(uuid, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.geste_quete(uuid, text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decider_evolution(uuid, text, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.geste_quete(uuid, text, text, uuid) TO authenticated, service_role;
