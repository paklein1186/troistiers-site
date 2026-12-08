-- Espace coordination (demande de PA du 8/12) : le site ouvre l'espace coordination à qui porte le badge « Coordination »
-- de la base (niveau 5), le même qui décide déjà qui peut trancher dans les files de la coordination.
CREATE FUNCTION public.est_coordination(p_acteur uuid DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(public.niveau_reseau(public.acteur(p_acteur)) >= 5, false);
$$;
REVOKE ALL ON FUNCTION public.est_coordination(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.est_coordination(uuid) TO authenticated, service_role;
