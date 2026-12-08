-- Cadre pour rejoindre un projet, lu depuis la fiche du projet (note complémentaire au pont, décision de PA du 8/12).
-- Tout le reste existe déjà (20261209120000_chantiers_modele.sql) : publier_cadre, rejoindre_chantier, decider_demande,
-- accepter_cadre, modifier_intention, regler_adhesion_chantier, tableau_rejoindre. Cette fonction rassemble ce que la fiche
-- d'un projet doit afficher, selon le rang de la personne sur son chantier (mêmes règles que fiche_chantier).
CREATE FUNCTION public.cadre_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_chantier uuid := public.chantier_du_projet(p_projet);
        v jsonb;
        v_rang int;
        k public.chantier_cadres;
BEGIN
  IF v_chantier IS NULL THEN RETURN NULL; END IF;
  v := public.fiche_chantier(v_chantier, p_acteur);
  IF v IS NULL THEN RETURN NULL; END IF;
  v_rang := (v ->> 'rang')::int;
  SELECT * INTO k FROM public.chantier_cadres WHERE chantier_id = v_chantier ORDER BY version DESC LIMIT 1;
  RETURN jsonb_build_object(
    'chantier', v_chantier,
    'rang', v_rang,
    'statut', v ->> 'statut',
    'adhesion', v ->> 'adhesion',
    'quete', v ->> 'ctg_quest_id',
    'intention_max', (SELECT valeur::text::int FROM public.reglages_chantiers WHERE cle = 'intention_longueur_max'),
    'cadre', CASE WHEN k.version IS NOT NULL THEN jsonb_build_object(
      'version', k.version, 'intention', k.intention, 'modalites', k.modalites, 'publie_le', k.publie_le,
      'pressenties', CASE WHEN v_rang >= 2 THEN k.pressenties END) END,
    'mon_role', v -> 'mon_role',
    'ma_demande', v -> 'ma_demande',
    'demandes', CASE WHEN v_rang >= 3 THEN v -> 'demandes' END,
    -- Parties prenantes qui n'ont pas encore accepté la dernière version (elles gardent leur accès : réglage « garde »).
    'en_retard', CASE WHEN v_rang >= 3 AND k.version IS NOT NULL THEN (
      SELECT COALESCE(jsonb_agg(jsonb_build_object('nom', p.nom, 'version', m.cadre_version) ORDER BY p.nom), '[]'::jsonb)
      FROM public.chantier_membres m JOIN public.personnes p ON p.id = m.personne_id
      WHERE m.chantier_id = v_chantier AND m.role <> 'referent' AND m.cadre_version IS DISTINCT FROM k.version) END);
END;
$$;
REVOKE ALL ON FUNCTION public.cadre_projet(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cadre_projet(uuid, uuid) TO authenticated, service_role;
