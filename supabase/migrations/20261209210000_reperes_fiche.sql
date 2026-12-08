-- Lieux, territoires et organisations : reliés sur la fiche du projet, au moment où ça sert (option 2 de PA du 8/12).
-- La page Identités ne garde que les personnes. Sur la fiche d'un projet, la coordination voit les noms que le projet
-- cite (lieu du Pilote, lieu nommé dans le titre, partenaires et financeurs sans fiche) et les relie : un lieu à sa fiche
-- sur le site (qui vient de Space2 et connaît sa guilde ChangeTheGame : le triangle lieu ↔ projet ↔ guilde), une commune
-- à son territoire, une organisation ou un réseau à sa guilde ou son organisation CTG. Le lien vaut pour tous les projets
-- qui citent le même nom (une information, une seule base). Fonctions de décision inchangées (trancher_identite_entite,
-- citer_lieu).

CREATE FUNCTION public.noms_du_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  PERFORM public.recenser_entites();
  RETURN COALESCE((
    SELECT jsonb_agg(jsonb_build_object(
             'cle', a.cle, 'libelle', a.libelle, 'type_entite', a.type_entite, 'statut', a.statut,
             'cible', a.cible, 'cible_id', a.cible_id, 'cible_nom', a.cible_nom, 'motif', a.motif,
             'roles', (SELECT jsonb_agg(DISTINCT o->>'role') FROM jsonb_array_elements(a.occurrences) o WHERE o->>'projet' = p_projet::text),
             'autres', (SELECT count(DISTINCT o->>'projet') FROM jsonb_array_elements(a.occurrences) o WHERE o->>'projet' <> p_projet::text))
           ORDER BY a.type_entite, a.libelle)
    FROM public.alias_entites a
    WHERE EXISTS (SELECT 1 FROM jsonb_array_elements(a.occurrences) o WHERE o->>'projet' = p_projet::text)), '[]'::jsonb);
END;
$$;
REVOKE ALL ON FUNCTION public.noms_du_projet(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.noms_du_projet(uuid, uuid) TO authenticated, service_role;

-- Correctif : un nom de lieu tapé avec des espaces en trop est gardé avec des espaces simples.
CREATE OR REPLACE FUNCTION public.citer_lieu(p_projet uuid, p_nom text, p_retirer boolean DEFAULT false, p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_cle text := public.cle_entite(p_nom);
        v_nom text := regexp_replace(trim(COALESCE(p_nom, '')), '\s+', ' ', 'g');
BEGIN
  IF v_cle IS NULL OR length(v_nom) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION 'nom du lieu : 2 à 120 caractères' USING ERRCODE = 'check_violation';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.projets WHERE id = p_projet) THEN
    RAISE EXCEPTION 'projet inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  IF p_retirer THEN
    DELETE FROM public.lieux_cites WHERE projet_id = p_projet AND cle = v_cle;
    -- Un nom qui n'est plus cité nulle part et jamais tranché disparaît de la liste.
    PERFORM public.recenser_entites();
    DELETE FROM public.alias_entites a WHERE a.cle = v_cle AND a.statut = 'a_valider'
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(a.occurrences) o WHERE o->>'role' <> 'lieu_titre')
      AND NOT EXISTS (SELECT 1 FROM public.lieux_cites l WHERE l.cle = v_cle);
  ELSE
    INSERT INTO public.lieux_cites (projet_id, cle, nom, ajoute_par) VALUES (p_projet, v_cle, v_nom, v_acteur)
    ON CONFLICT (projet_id, cle) DO NOTHING;
    PERFORM public.recenser_entites();
  END IF;
  PERFORM public.noter(v_acteur, 'humain', CASE WHEN p_retirer THEN 'lieu_cite_retire' ELSE 'lieu_cite' END,
                       'projet', p_projet::text, NULL, jsonb_build_object('nom', v_nom));
  RETURN v_cle;
END;
$$;
UPDATE public.lieux_cites SET nom = regexp_replace(trim(nom), '\s+', ' ', 'g') WHERE nom ~ '\s\s';
