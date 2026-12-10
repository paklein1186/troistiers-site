-- Retour en arrière de 20261210180000_gestes_reunions_decisions.sql : geste_quete ne connaît plus que la mise à jour et le besoin.
CREATE OR REPLACE FUNCTION public.geste_quete(p_projet uuid, p_type text, p_texte text, p_acteur uuid DEFAULT NULL)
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
