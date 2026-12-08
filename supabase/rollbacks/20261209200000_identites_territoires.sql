-- Retour en arrière : plus de territoires ni de lieux nommés à la main dans Identités (définitions du 8/12).
-- Les noms rangés parmi les territoires redeviennent des lieux à valider.
DROP FUNCTION IF EXISTS public.reperes_projet(uuid);
DROP FUNCTION IF EXISTS public.citer_lieu(uuid, text, boolean, uuid);
DROP TABLE IF EXISTS public.lieux_cites;
UPDATE public.alias_entites SET statut = 'a_valider', cible = NULL, cible_id = NULL, cible_nom = NULL
  WHERE cible = 'ctg_territoire';
UPDATE public.alias_entites SET type_entite = 'lieu' WHERE type_entite = 'territoire';
DELETE FROM public.alias_entites a WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(a.occurrences) o WHERE o->>'role' <> 'lieu_titre');
ALTER TABLE public.alias_entites DROP CONSTRAINT IF EXISTS alias_entites_type_entite_check;
ALTER TABLE public.alias_entites ADD CONSTRAINT alias_entites_type_entite_check CHECK (type_entite IN ('lieu', 'organisation'));
ALTER TABLE public.alias_entites DROP CONSTRAINT IF EXISTS alias_entites_cible_check;
ALTER TABLE public.alias_entites ADD CONSTRAINT alias_entites_cible_check CHECK (cible IN ('ctg_guild', 'ctg_company', 'space2_lieu'));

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
    IF p_cible NOT IN ('ctg_guild', 'ctg_company', 'space2_lieu') OR nullif(trim(p_cible_id), '') IS NULL THEN
      RAISE EXCEPTION 'fiche incomplète' USING ERRCODE = 'check_violation';
    END IF;
    v_statut := 'valide';
    UPDATE public.alias_entites SET statut = 'valide', cible = p_cible, cible_id = trim(p_cible_id),
      cible_nom = nullif(trim(p_cible_nom), ''), motif = NULL, decide_par = v_acteur, decide_le = now()
    WHERE cle = p_cle;
    -- Les liens « sans fiche » des projets portant ce nom pointent désormais vers la guilde ou l'organisation CTG.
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
