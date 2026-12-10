-- Réunions et décisions de quête depuis la fiche projet (point 3, changethegame#100) : geste_quete accepte deux types
-- de plus, pour garder la trace dans le journal de la base. Les droits ne changent pas : référent·e du projet ou
-- coordination, quête activée depuis le site et sans veto. Chez ChangeTheGame, la base vérifie de son côté que la
-- personne est responsable de la quête.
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
  IF p_type NOT IN ('mise_a_jour', 'besoin', 'reunion', 'decision') THEN RAISE EXCEPTION 'geste inconnu' USING ERRCODE = 'check_violation'; END IF;
  PERFORM public.noter(v_acteur, 'humain', 'geste_quete_' || p_type, 'projet', p_projet::text, NULL,
                       jsonb_build_object('quete', v_quete, 'texte', left(p_texte, 500)));
  RETURN v_quete;
END;
$$;
