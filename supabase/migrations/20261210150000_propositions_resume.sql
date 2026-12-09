-- Base Trois-Tiers — « Demander une proposition » pour le résumé et les enjeux (demande de PA du 9/12/2026, option A).
--
-- La tâche planifiée « Traduction et rédaction des brouillons » rédigeait déjà un premier jet quand le résumé ou les enjeux
-- étaient vides (migration 20261209100000). Désormais, qui gère la diffusion d'un projet (coordination, ou droit
-- « fixer_sensibilité ») peut demander une proposition à tout moment, même quand les champs sont remplis, avec une consigne
-- facultative. La proposition est rangée à part (resume_propose, enjeux_propose) : elle n'écrase jamais le texte en place ;
-- la personne la reprend dans le formulaire (puis enregistre ou valide comme d'habitude) ou l'écarte.
-- Le site n'appelle toujours aucun modèle (décision du 4/12, option A) : la tâche passe 4 fois par jour.

ALTER TABLE public.projets
  ADD COLUMN resume_propose text,
  ADD COLUMN enjeux_propose text,
  ADD COLUMN proposition_consigne text,
  ADD COLUMN proposition_demandee_le timestamptz,
  ADD COLUMN proposition_demandee_par uuid,
  ADD COLUMN proposition_redigee_le timestamptz;

CREATE FUNCTION public.gere_diffusion(p_acteur uuid, p_projet uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p_acteur IS NOT NULL AND (public.niveau_reseau(p_acteur) >= 5 OR public.a_droit(p_acteur, p_projet, 'fixer_sensibilite'));
$$;

-- Demande en attente : demandée et pas encore traitée par la tâche.
CREATE FUNCTION public.proposition_en_attente(pr public.projets) RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
  SELECT pr.proposition_demandee_le IS NOT NULL
     AND pr.proposition_demandee_le > COALESCE(pr.proposition_redigee_le, '-infinity'::timestamptz);
$$;

CREATE FUNCTION public.demander_proposition(p_projet uuid, p_consigne text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.projets WHERE id = p_projet) THEN
    RAISE EXCEPTION 'projet introuvable' USING ERRCODE = 'check_violation';
  END IF;
  IF NOT public.gere_diffusion(v_acteur, p_projet) THEN
    RAISE EXCEPTION 'réservé aux gestionnaires de la diffusion' USING ERRCODE = 'insufficient_privilege';
  END IF;
  UPDATE public.projets SET
    proposition_demandee_le = now(),
    proposition_demandee_par = v_acteur,
    proposition_consigne = nullif(left(trim(p_consigne), 300), '')
  WHERE id = p_projet;
  PERFORM public.noter(v_acteur, 'humain', 'proposition_demandee', 'projet', p_projet::text, NULL, '{}'::jsonb);
END;
$$;

CREATE FUNCTION public.ecarter_proposition(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
BEGIN
  IF NOT public.gere_diffusion(v_acteur, p_projet) THEN
    RAISE EXCEPTION 'réservé aux gestionnaires de la diffusion' USING ERRCODE = 'insufficient_privilege';
  END IF;
  UPDATE public.projets SET resume_propose = NULL, enjeux_propose = NULL, proposition_consigne = NULL WHERE id = p_projet;
END;
$$;

-- Ce que voit la personne qui gère la diffusion (rien pour les autres).
CREATE FUNCTION public.proposition_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  pr public.projets;
BEGIN
  SELECT * INTO pr FROM public.projets WHERE id = p_projet;
  IF NOT FOUND OR NOT public.gere_diffusion(v_acteur, p_projet) THEN RETURN NULL; END IF;
  RETURN jsonb_build_object(
    'resume', pr.resume_propose, 'enjeux', pr.enjeux_propose, 'consigne', pr.proposition_consigne,
    'demandee_le', pr.proposition_demandee_le, 'redigee_le', pr.proposition_redigee_le,
    'en_attente', public.proposition_en_attente(pr));
END;
$$;

-- La tâche lit d'abord les demandes, puis les projets aux champs vides pas encore vus (20 au plus en tout).
CREATE OR REPLACE FUNCTION public.resumes_a_rediger() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.cle_service_valide('traduction') THEN
    RAISE EXCEPTION 'clé de traduction refusée' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
            'id', p.id, 'titre', p.titre, 'nature', p.nature, 'territoire', p.territoire, 'theme', p.theme,
            'etape', p.etape, 'sensibilite', p.sensibilite, 'phrase_publique', p.phrase_publique,
            'manque_resume', p.resume_public IS NULL, 'manque_enjeux', p.enjeux IS NULL,
            'demande', p.demande,
            'consigne', CASE WHEN p.demande THEN p.proposition_consigne END,
            'resume_actuel', CASE WHEN p.demande THEN p.resume_public END,
            'enjeux_actuels', CASE WHEN p.demande THEN p.enjeux END,
            'fiche', jsonb_strip_nulls(jsonb_build_object(
              'type', p.fiche ->> 'type', 'lieu', p.fiche ->> 'lieu', 'contexte', p.fiche ->> 'contexte',
              'demandes', p.fiche ->> 'demandes', 'prochaines_actions', p.fiche -> 'prochaines_actions'))))
          ORDER BY p.demande DESC, p.cree_le), '[]'::jsonb)
          FROM (SELECT p.*, public.proposition_en_attente(p) AS demande FROM public.projets p
                WHERE public.proposition_en_attente(p)
                   OR ((p.resume_public IS NULL OR p.enjeux IS NULL) AND p.resume_auto_le IS NULL AND p.clos_le IS NULL)
                ORDER BY public.proposition_en_attente(p) DESC, p.cree_le LIMIT 20) p);
END;
$$;

-- Demande en attente : la proposition est rangée à part (null = la tâche s'abstient), jamais dans les champs en place.
-- Sinon, comportement d'origine : premier jet seulement là où rien n'existe.
CREATE OR REPLACE FUNCTION public.rediger_resume(p_projet uuid, p_resume text DEFAULT NULL, p_enjeux text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pr public.projets;
  v_resume text := nullif(left(trim(p_resume), 600), '');
  v_enjeux text := nullif(left(trim(p_enjeux), 1200), '');
  v_ecrit boolean;
BEGIN
  IF NOT public.cle_service_valide('traduction') THEN
    RAISE EXCEPTION 'clé de traduction refusée' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT * INTO pr FROM public.projets WHERE id = p_projet FOR UPDATE;
  IF NOT FOUND THEN RETURN 'introuvable'; END IF;
  IF public.proposition_en_attente(pr) THEN
    UPDATE public.projets SET
      resume_propose = v_resume, enjeux_propose = v_enjeux, proposition_redigee_le = now(),
      resume_auto_le = COALESCE(resume_auto_le, now())
    WHERE id = p_projet;
    IF v_resume IS NOT NULL OR v_enjeux IS NOT NULL THEN
      PERFORM public.noter(NULL, 'agent', 'proposition_redigee', 'projet', p_projet::text, NULL, '{}'::jsonb);
      RETURN 'propose';
    END IF;
    RETURN 'vu';
  END IF;
  v_ecrit := (pr.resume_public IS NULL AND v_resume IS NOT NULL) OR (pr.enjeux IS NULL AND v_enjeux IS NOT NULL);
  UPDATE public.projets SET
    resume_public = CASE WHEN resume_public IS NULL THEN v_resume ELSE resume_public END,
    resume_valide = CASE WHEN resume_public IS NULL THEN false ELSE resume_valide END,
    enjeux = CASE WHEN enjeux IS NULL THEN v_enjeux ELSE enjeux END,
    enjeux_valide = CASE WHEN enjeux IS NULL THEN false ELSE enjeux_valide END,
    resume_auto_le = now()
  WHERE id = p_projet RETURNING * INTO pr;
  UPDATE public.projets SET brouillon_langue_vue = public.empreinte_brouillon(pr) WHERE id = p_projet;
  IF v_ecrit THEN
    PERFORM public.noter(NULL, 'agent', 'resume_redige_auto', 'projet', p_projet::text, NULL, '{}'::jsonb);
  END IF;
  RETURN CASE WHEN v_ecrit THEN 'redige' ELSE 'vu' END;
END;
$$;

REVOKE ALL ON FUNCTION public.gere_diffusion(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.demander_proposition(uuid, text, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.ecarter_proposition(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.proposition_projet(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.demander_proposition(uuid, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.ecarter_proposition(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.proposition_projet(uuid, uuid) TO authenticated, service_role;
