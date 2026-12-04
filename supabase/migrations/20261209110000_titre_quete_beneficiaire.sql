-- Base Trois-Tiers — titre des quêtes d'accompagnement (demande de PA du 4/12/2026).
--
-- Remplace « Accompagnement · <lieu> · <enjeu> » (28/11) : le titre commence par ce qui identifie la mission, le
-- bénéficiaire, le partenaire ou le titre du projet ; la localité reste dans le champ territoire et le type dans les
-- étiquettes (type:accompagnement, taille:1).
--   1. une entité liée au projet (commanditaire, puis lieu concerné, puis partenaire) : « <entité> · <enjeu ou titre> » ;
--   2. sinon le titre du projet, sans le mot « Mission » en tête, suivi de « · <enjeu en 2 mots> » s'il y en a un.
-- Un morceau déjà contenu dans le premier n'est pas répété. Les autres types de quête gardent le titre du projet.

CREATE OR REPLACE FUNCTION public.titre_quete(pr public.projets)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_entite text;
  v_titre text := trim(regexp_replace(pr.titre, '^\s*mission\s*[:·–-]?\s*', '', 'i'));
  v_enjeu text := nullif(trim(pr.enjeu_court), '');
  v_suite text;
BEGIN
  IF public.type_quete_de(pr) <> 'accompagnement' THEN RETURN pr.titre; END IF;
  IF v_titre = '' THEN v_titre := pr.titre; END IF;
  v_titre := upper(left(v_titre, 1)) || substr(v_titre, 2);
  SELECT e.entite_nom INTO v_entite FROM public.projet_entites e
  WHERE e.projet_id = pr.id AND e.role IN ('commanditaire', 'lieu_concerne', 'partenaire')
  ORDER BY array_position(ARRAY['commanditaire', 'lieu_concerne', 'partenaire'], e.role), e.cree_le
  LIMIT 1;
  IF v_entite IS NULL OR strpos(lower(v_titre), lower(v_entite)) > 0 THEN
    -- Pas d'entité, ou déjà nommée dans le titre : le titre du projet suffit.
    v_suite := CASE WHEN v_enjeu IS NOT NULL AND strpos(lower(v_titre), lower(v_enjeu)) = 0 THEN ' · ' || v_enjeu ELSE '' END;
    RETURN left(v_titre || v_suite, 200);
  END IF;
  v_suite := COALESCE(v_enjeu, v_titre);
  RETURN left(v_entite || CASE WHEN strpos(lower(v_entite), lower(v_suite)) > 0 THEN '' ELSE ' · ' || v_suite END, 200);
END;
$$;
REVOKE ALL ON FUNCTION public.titre_quete(public.projets) FROM PUBLIC, anon, authenticated;
