-- Base Trois-Tiers — résumés et enjeux rédigés automatiquement, en brouillon (décision de PA du 4/12/2026).
--
-- Un projet sans résumé ne peut pas devenir une quête et n'a rien à valider sur la page Brouillons. La tâche planifiée de
-- traduction (session Claude, clé « traduction ») rédige maintenant aussi un premier jet quand le résumé ou les enjeux
-- sont vides. Choix de PA : elle lit le titre, la nature, le territoire, le thème, l'étape et la fiche de mission
-- (type, lieu, contexte, demandes, prochaines actions) ; jamais le référent, les alias, les sources, les notes, les tâches
-- ni le budget. Tous les projets, sensibles compris (le résumé d'un sensible ne s'affiche qu'où son titre est visible).
-- Le texte reste un brouillon : la validation est toujours humaine (fiche du projet ou /membre/projets/brouillons).
-- Le site n'appelle toujours aucun modèle (décision du 4/12, option A).

ALTER TABLE public.projets ADD COLUMN resume_auto_le timestamptz;   -- dernière proposition (ou abstention) de la tâche

-- Projets sans résumé ou sans enjeux, pas encore vus par la tâche (20 au plus).
CREATE FUNCTION public.resumes_a_rediger() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.cle_service_valide('traduction') THEN
    RAISE EXCEPTION 'clé de traduction refusée' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'id', p.id, 'titre', p.titre, 'nature', p.nature, 'territoire', p.territoire, 'theme', p.theme,
            'etape', p.etape, 'sensibilite', p.sensibilite, 'phrase_publique', p.phrase_publique,
            'manque_resume', p.resume_public IS NULL, 'manque_enjeux', p.enjeux IS NULL,
            'fiche', jsonb_strip_nulls(jsonb_build_object(
              'type', p.fiche ->> 'type', 'lieu', p.fiche ->> 'lieu', 'contexte', p.fiche ->> 'contexte',
              'demandes', p.fiche ->> 'demandes', 'prochaines_actions', p.fiche -> 'prochaines_actions')))
          ORDER BY p.cree_le), '[]'::jsonb)
          FROM (SELECT * FROM public.projets p
                WHERE (p.resume_public IS NULL OR p.enjeux IS NULL)
                  AND p.resume_auto_le IS NULL AND p.clos_le IS NULL
                ORDER BY p.cree_le LIMIT 20) p);
END;
$$;

-- Écrit le premier jet (jamais validé) seulement là où rien n'existe encore ; null = la tâche s'abstient. Le projet est
-- marqué vu dans tous les cas, et le texte écrit est déjà en français (la traduction ne le relit pas).
CREATE FUNCTION public.rediger_resume(p_projet uuid, p_resume text DEFAULT NULL, p_enjeux text DEFAULT NULL)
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

REVOKE ALL ON FUNCTION public.resumes_a_rediger() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.rediger_resume(uuid, text, text) FROM PUBLIC;
-- Appelées avec la clé publique (rôle anon) : la clé de traduction fait la vérification.
GRANT EXECUTE ON FUNCTION public.resumes_a_rediger() TO anon, service_role;
GRANT EXECUTE ON FUNCTION public.rediger_resume(uuid, text, text) TO anon, service_role;
