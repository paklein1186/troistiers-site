-- Retour en arrière : le type de groupe ne règle plus la visibilité ; plus de compteur des demandes.
-- Les visibilités déjà réglées restent.
CREATE OR REPLACE FUNCTION public.publier_cadre(p_chantier uuid, p_intention text, p_modalites jsonb, p_pressenties jsonb DEFAULT '[]'::jsonb,
                                     p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, p_chantier, 3);
        v_version int;
BEGIN
  IF nullif(trim(p_intention), '') IS NULL THEN
    RAISE EXCEPTION 'le cadre doit dire l''intention du chantier' USING ERRCODE = 'check_violation';
  END IF;
  PERFORM public.verifier_modalites(p_modalites);
  SELECT COALESCE(max(version), 0) + 1 INTO v_version FROM public.chantier_cadres WHERE chantier_id = p_chantier;
  INSERT INTO public.chantier_cadres (chantier_id, version, intention, modalites, pressenties, auteur)
  VALUES (p_chantier, v_version, trim(p_intention), COALESCE(p_modalites, '{}'::jsonb), COALESCE(p_pressenties, '[]'::jsonb), v_acteur);
  -- Nouvelle version : les parties prenantes qui ne l'ont pas encore acceptée passent en lecture seule jusqu'à ce qu'elles
  -- l'acceptent (décision de PA du 8/12) ; le référent peut leur rendre l'édition. La première version ne change rien.
  IF v_version > 1 THEN
    UPDATE public.chantier_membres SET droit = 'lecture', lecture_cadre = true
    WHERE chantier_id = p_chantier AND role = 'partie_prenante' AND droit = 'edition';
  END IF;
  -- Le type de groupe fixe qui voit le projet (décision de PA du 8/12) : transparent = public, semi-transparent = membres,
  -- fermé = l'équipe seule. Il s'applique au projet (sensibilité de sa fiche) et à son chantier (niveau d'affichage).
  PERFORM public.noter(v_acteur, 'humain', 'cadre_publie', 'chantier', p_chantier::text, NULL, jsonb_build_object('version', v_version));
  RETURN v_version;
END;
$$;

CREATE OR REPLACE FUNCTION public.tableau_rejoindre(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN jsonb_build_object(
    'demandes', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', d.id, 'chantier', c.id, 'titre', c.titre, 'nom', p.nom,
                                                              'intention', d.intention, 'le', d.accepte_le) ORDER BY d.accepte_le), '[]'::jsonb)
                 FROM public.chantier_demandes d JOIN public.chantiers c ON c.id = d.chantier_id
                 JOIN public.personnes p ON p.id = d.personne_id WHERE d.statut = 'en_attente'),
    'cadre_non_accepte', (SELECT COALESCE(jsonb_agg(jsonb_build_object('chantier', c.id, 'titre', c.titre, 'nom', p.nom,
                                                                       'version_acceptee', m.cadre_version, 'version_actuelle', k.v)
                                                    ORDER BY c.titre, p.nom), '[]'::jsonb)
                          FROM public.chantier_membres m JOIN public.chantiers c ON c.id = m.chantier_id
                          JOIN public.personnes p ON p.id = m.personne_id
                          JOIN (SELECT chantier_id, max(version) v FROM public.chantier_cadres GROUP BY chantier_id) k ON k.chantier_id = c.id
                          WHERE c.ctg_quest_id IS NULL AND m.cadre_version IS DISTINCT FROM k.v));
END;
$$;

DROP FUNCTION IF EXISTS public.nb_demandes_rejoindre(uuid);
DROP FUNCTION IF EXISTS public.appliquer_type_groupe(uuid, text, uuid);
