-- Identités : les territoires (décision de PA du 8/12, option A).
--
-- Le Pilote range souvent la commune dans le champ « lieu » d'une mission (« Ottignies ») et le nom du vrai lieu dans le
-- titre (« La Briktrie · campagne de collecte de fonds (Ottignies) »). Deux ajouts :
-- 1. un nom cité peut être un territoire, relié à sa fiche de territoire sur ChangeTheGame (table territories : commune,
--    province, région…). Valider un territoire range le nom parmi les territoires ;
-- 2. la coordination peut nommer le vrai lieu d'une mission (lu dans le titre) : il devient un nom à relier comme les
--    autres (lieu Space2…). Rien n'est écrit dans ChangeTheGame ni dans la copie du Pilote.

ALTER TABLE public.alias_entites DROP CONSTRAINT IF EXISTS alias_entites_type_entite_check;
ALTER TABLE public.alias_entites ADD CONSTRAINT alias_entites_type_entite_check
  CHECK (type_entite IN ('lieu', 'organisation', 'territoire'));
ALTER TABLE public.alias_entites DROP CONSTRAINT IF EXISTS alias_entites_cible_check;
ALTER TABLE public.alias_entites ADD CONSTRAINT alias_entites_cible_check
  CHECK (cible IN ('ctg_guild', 'ctg_company', 'space2_lieu', 'ctg_territoire'));

-- Lieux nommés à la main par la coordination pour une mission (le nom du lieu tiré du titre).
CREATE TABLE public.lieux_cites (
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  cle text NOT NULL,
  nom text NOT NULL CHECK (length(trim(nom)) BETWEEN 2 AND 120),
  ajoute_par uuid REFERENCES public.personnes(id),
  ajoute_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (projet_id, cle)
);
ALTER TABLE public.lieux_cites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lieux_cites FROM anon, authenticated;

-- Recensement : les lieux nommés à la main s'ajoutent aux noms cités. Le type déjà choisi n'est jamais écrasé.
CREATE OR REPLACE FUNCTION public.recenser_entites()
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n int;
BEGIN
  WITH cites AS (
    SELECT public.cle_entite(p.territoire) AS cle, trim(p.territoire) AS libelle, 'lieu' AS type_entite,
           jsonb_build_object('projet', p.id, 'titre', p.titre, 'role', 'lieu_concerne') AS occ
    FROM public.projets p WHERE p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL AND public.cle_entite(p.territoire) IS NOT NULL
    UNION ALL
    SELECT public.cle_entite(e.entite_nom), trim(e.entite_nom),
           CASE WHEN e.role = 'lieu_concerne' THEN 'lieu' ELSE 'organisation' END,
           jsonb_build_object('projet', p.id, 'titre', p.titre, 'role', e.role)
    FROM public.projet_entites e JOIN public.projets p ON p.id = e.projet_id WHERE e.entite_ctg = 'AUTRE'
    UNION ALL
    SELECT l.cle, trim(l.nom), 'lieu', jsonb_build_object('projet', p.id, 'titre', p.titre, 'role', 'lieu_titre')
    FROM public.lieux_cites l JOIN public.projets p ON p.id = l.projet_id
  ), groupes AS (
    SELECT cle, min(libelle) AS libelle, min(type_entite) AS type_entite, jsonb_agg(DISTINCT occ) AS occurrences
    FROM cites WHERE cle IS NOT NULL GROUP BY cle
  )
  INSERT INTO public.alias_entites (cle, libelle, type_entite, occurrences)
  SELECT cle, libelle, type_entite, occurrences FROM groupes
  ON CONFLICT (cle) DO UPDATE SET occurrences = EXCLUDED.occurrences;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;

-- Nommer le vrai lieu d'une mission (ou le retirer avec p_retirer).
CREATE FUNCTION public.citer_lieu(p_projet uuid, p_nom text, p_retirer boolean DEFAULT false, p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_cle text := public.cle_entite(p_nom);
BEGIN
  IF v_cle IS NULL OR length(trim(p_nom)) NOT BETWEEN 2 AND 120 THEN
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
    INSERT INTO public.lieux_cites (projet_id, cle, nom, ajoute_par) VALUES (p_projet, v_cle, trim(p_nom), v_acteur)
    ON CONFLICT (projet_id, cle) DO NOTHING;
    PERFORM public.recenser_entites();
  END IF;
  PERFORM public.noter(v_acteur, 'humain', CASE WHEN p_retirer THEN 'lieu_cite_retire' ELSE 'lieu_cite' END,
                       'projet', p_projet::text, NULL, jsonb_build_object('nom', trim(p_nom)));
  RETURN v_cle;
END;
$$;

-- Trancher une entité : accepte aussi un territoire de ChangeTheGame (le nom passe alors parmi les territoires).
CREATE OR REPLACE FUNCTION public.trancher_identite_entite(p_cle text, p_cible text, p_cible_id text, p_cible_nom text,
                                                p_sans_fiche boolean DEFAULT false, p_motif text DEFAULT NULL,
                                                p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        e public.alias_entites;
        v_statut text;
BEGIN
  SELECT * INTO e FROM public.alias_entites WHERE cle = p_cle;
  IF NOT FOUND THEN RAISE EXCEPTION 'entité inconnue' USING ERRCODE = 'no_data_found'; END IF;
  IF p_cible IS NOT NULL THEN
    IF p_cible NOT IN ('ctg_guild', 'ctg_company', 'space2_lieu', 'ctg_territoire') OR nullif(trim(p_cible_id), '') IS NULL THEN
      RAISE EXCEPTION 'fiche incomplète' USING ERRCODE = 'check_violation';
    END IF;
    v_statut := 'valide';
    UPDATE public.alias_entites SET statut = 'valide', cible = p_cible, cible_id = trim(p_cible_id),
      cible_nom = nullif(trim(p_cible_nom), ''), motif = NULL, decide_par = v_acteur, decide_le = now(),
      type_entite = CASE WHEN p_cible = 'ctg_territoire' THEN 'territoire'
                         WHEN type_entite = 'territoire' AND p_cible = 'space2_lieu' THEN 'lieu'
                         WHEN type_entite = 'territoire' THEN 'organisation'
                         ELSE type_entite END
    WHERE cle = p_cle;
    IF p_cible IN ('ctg_guild', 'ctg_company') AND trim(p_cible_id) ~ '^[A-Za-z0-9_-]{1,64}$' THEN
      UPDATE public.projet_entites pe SET entite_ctg = CASE p_cible WHEN 'ctg_guild' THEN 'GUILD' ELSE 'COMPANY' END,
        entite_id = trim(p_cible_id), entite_nom = left(COALESCE(nullif(trim(p_cible_nom), ''), pe.entite_nom), 120)
      WHERE pe.entite_ctg = 'AUTRE' AND public.cle_entite(pe.entite_nom) = p_cle
        AND NOT EXISTS (SELECT 1 FROM public.projet_entites autre
                        WHERE autre.projet_id = pe.projet_id AND autre.role = pe.role
                          AND autre.entite_ctg = CASE p_cible WHEN 'ctg_guild' THEN 'GUILD' ELSE 'COMPANY' END
                          AND autre.entite_id = trim(p_cible_id));
    END IF;
  ELSE
    v_statut := CASE WHEN p_sans_fiche THEN 'sans_fiche' ELSE 'a_valider' END;
    UPDATE public.alias_entites SET statut = v_statut, cible = NULL, cible_id = NULL, cible_nom = NULL,
      motif = CASE WHEN p_sans_fiche THEN nullif(trim(p_motif), '') END, decide_par = v_acteur, decide_le = now()
    WHERE cle = p_cle;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'identite_entite_' || v_statut, 'entite', p_cle, to_jsonb(e) - 'occurrences',
                       jsonb_build_object('cible', p_cible, 'cible_id', p_cible_id));
  RETURN v_statut;
END;
$$;

-- Pour plus tard (filtres et badges par territoire) : le territoire CTG et le lieu reliés d'une mission.
CREATE FUNCTION public.reperes_projet(p_projet uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'territoires', COALESCE((SELECT jsonb_agg(DISTINCT jsonb_build_object('id', a.cible_id, 'nom', a.cible_nom))
       FROM public.alias_entites a, jsonb_array_elements(a.occurrences) o
       WHERE a.statut = 'valide' AND a.cible = 'ctg_territoire' AND o->>'projet' = p_projet::text), '[]'::jsonb),
    'lieux', COALESCE((SELECT jsonb_agg(DISTINCT jsonb_build_object('cible', a.cible, 'id', a.cible_id, 'nom', a.cible_nom))
       FROM public.alias_entites a, jsonb_array_elements(a.occurrences) o
       WHERE a.statut = 'valide' AND a.type_entite = 'lieu' AND o->>'projet' = p_projet::text), '[]'::jsonb));
$$;

REVOKE ALL ON FUNCTION public.reperes_projet(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reperes_projet(uuid) TO service_role;
REVOKE ALL ON FUNCTION public.citer_lieu(uuid, text, boolean, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.citer_lieu(uuid, text, boolean, uuid) TO authenticated, service_role;
