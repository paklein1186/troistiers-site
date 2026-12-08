-- Retour en arrière : rubriques, mode d'entrée à trois valeurs, droits des membres. Les fonctions reprennent leur version
-- précédente ; les badges « Lecture » posés restent (les retirer à la main si besoin).
DROP FUNCTION IF EXISTS public.regler_droit_membre(uuid, uuid, text, uuid);

CREATE OR REPLACE FUNCTION public.publier_cadre(p_chantier uuid, p_intention text, p_modalites jsonb, p_pressenties jsonb DEFAULT '[]'::jsonb,
                                     p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, p_chantier, 3);
        v_version int;
BEGIN
  IF nullif(trim(p_intention), '') IS NULL THEN
    RAISE EXCEPTION 'le cadre doit dire l''intention du chantier' USING ERRCODE = 'check_violation';
  END IF;
  SELECT COALESCE(max(version), 0) + 1 INTO v_version FROM public.chantier_cadres WHERE chantier_id = p_chantier;
  INSERT INTO public.chantier_cadres (chantier_id, version, intention, modalites, pressenties, auteur)
  VALUES (p_chantier, v_version, trim(p_intention), COALESCE(p_modalites, '{}'::jsonb), COALESCE(p_pressenties, '[]'::jsonb), v_acteur);
  PERFORM public.noter(v_acteur, 'humain', 'cadre_publie', 'chantier', p_chantier::text, NULL, jsonb_build_object('version', v_version));
  RETURN v_version;
END;
$$;

CREATE OR REPLACE FUNCTION public.accepter_cadre(p_chantier uuid, p_cadre_version int, p_intention text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.acteur(p_acteur);
BEGIN
  IF p_cadre_version IS DISTINCT FROM (SELECT max(version) FROM public.chantier_cadres WHERE chantier_id = p_chantier) THEN
    RAISE EXCEPTION 'ce n''est pas la version actuelle du cadre' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.chantier_membres SET cadre_version = p_cadre_version, cadre_accepte_le = now(),
    intention = CASE WHEN p_intention IS NULL THEN intention ELSE public.intention_valide(p_intention) END
  WHERE chantier_id = p_chantier AND personne_id = v_acteur;
  IF NOT FOUND THEN RAISE EXCEPTION 'vous n''êtes pas membre de ce chantier' USING ERRCODE = 'insufficient_privilege'; END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.rejoindre_chantier(p_chantier uuid, p_cadre_version int, p_modalites_acceptees boolean, p_intention text,
                                          p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_id uuid := public.chantier_actuel(p_chantier);
  c public.chantiers;
  v_version int;
  v_intention text;
  v_demande uuid;
BEGIN
  SELECT * INTO c FROM public.chantiers WHERE id = v_id;
  IF v_acteur IS NULL OR c.id IS NULL OR public.fiche_chantier(v_id, p_acteur) IS NULL THEN
    RAISE EXCEPTION 'chantier introuvable' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF c.ctg_quest_id IS NOT NULL THEN
    RAISE EXCEPTION 'la quête est active : la demande se fait sur ChangeTheGame' USING ERRCODE = 'check_violation';
  END IF;
  IF c.statut <> 'qualifie' THEN
    RAISE EXCEPTION 'ce chantier n''accueille pas de demandes' USING ERRCODE = 'check_violation';
  END IF;
  SELECT max(version) INTO v_version FROM public.chantier_cadres WHERE chantier_id = v_id;
  IF v_version IS NULL THEN
    RAISE EXCEPTION 'pas encore de cadre publié' USING ERRCODE = 'check_violation';
  END IF;
  IF p_cadre_version IS DISTINCT FROM v_version OR NOT COALESCE(p_modalites_acceptees, false) THEN
    RAISE EXCEPTION 'il faut valider le cadre actuel et accepter ses modalités' USING ERRCODE = 'check_violation';
  END IF;
  v_intention := public.intention_valide(p_intention);
  IF EXISTS (SELECT 1 FROM public.chantier_membres WHERE chantier_id = v_id AND personne_id = v_acteur) THEN
    RETURN 'deja_membre';
  END IF;
  UPDATE public.chantier_demandes SET statut = 'retiree' WHERE chantier_id = v_id AND personne_id = v_acteur AND statut = 'en_attente';
  INSERT INTO public.chantier_demandes (chantier_id, personne_id, intention, cadre_version)
  VALUES (v_id, v_acteur, v_intention, v_version) RETURNING id INTO v_demande;
  PERFORM public.noter(v_acteur, 'humain', 'demande_rejoindre', 'chantier', v_id::text, NULL, jsonb_build_object('demande', v_demande));
  IF c.adhesion = 'ouvert' THEN
    PERFORM public.trancher_demande(v_demande, true, NULL);
    RETURN 'acceptee';
  END IF;
  RETURN 'en_attente';
END;
$$;

CREATE OR REPLACE FUNCTION public.regler_adhesion_chantier(p_chantier uuid, p_adhesion text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, p_chantier, 3);
BEGIN
  UPDATE public.chantiers SET adhesion = p_adhesion, maj_le = now() WHERE id = p_chantier;
  PERFORM public.noter(v_acteur, 'humain', 'adhesion_chantier', 'chantier', p_chantier::text, NULL, jsonb_build_object('adhesion', p_adhesion));
END;
$$;

CREATE OR REPLACE FUNCTION public.equipe_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.acteur(p_acteur);
        v_chantier uuid := public.chantier_du_projet(p_projet);
        v_rang int;
        c public.chantiers;
BEGIN
  IF v_chantier IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO c FROM public.chantiers WHERE id = v_chantier;
  v_rang := public.rang_appelant(p_acteur, v_chantier);
  IF v_rang < 2 AND public.niveau_projet(v_acteur, p_projet) < 3 THEN RETURN NULL; END IF;
  RETURN jsonb_build_object(
    'chantier', v_chantier, 'type', c.type, 'type_confirme', c.type_confirme, 'referent_vacant', c.referent_vacant,
    'peut_gerer', v_rang >= 3, 'peut_designer_referent', v_rang >= 4,
    'membres', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', m.personne_id, 'nom', p.nom, 'role', m.role,
                                                             'intention', m.intention, 'ajoute_le', m.ajoute_le)
                                          ORDER BY m.role <> 'referent', p.nom)
                         FROM public.chantier_membres m JOIN public.personnes p ON p.id = m.personne_id
                         WHERE m.chantier_id = v_chantier), '[]'::jsonb),
    'candidats', CASE WHEN v_rang >= 3 THEN COALESCE((
        SELECT jsonb_agg(jsonb_build_object('id', p.id, 'nom', p.nom) ORDER BY p.nom)
        FROM public.personnes p
        WHERE p.nom IS NOT NULL AND public.niveau_reseau(p.id) >= 1
          AND NOT EXISTS (SELECT 1 FROM public.chantier_membres m WHERE m.chantier_id = v_chantier AND m.personne_id = p.id)), '[]'::jsonb) END);
END;
$$;

CREATE OR REPLACE FUNCTION public.equiper_membre_projet(p_projet uuid, p_personne uuid, p_role text, p_par uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_badge text := CASE p_role WHEN 'referent' THEN 'referent_mission' ELSE 'membre_equipe' END;
BEGIN
  IF p_projet IS NULL OR p_personne IS NULL THEN RETURN; END IF;
  -- Un référent qui redevient partie prenante perd le badge de référent donné par l'équipe.
  IF p_role <> 'referent' THEN
    UPDATE public.badge_attributions SET statut = 'expire', fin = now()
    WHERE personne_id = p_personne AND portee_type = 'projet' AND portee_id = p_projet AND badge_code = 'referent_mission'
      AND statut = 'actif' AND source = 'automatique' AND motif = 'équipe du projet';
  END IF;
  INSERT INTO public.badge_attributions (personne_id, badge_code, portee_type, portee_id, source, statut, accorde_par, motif)
  VALUES (p_personne, v_badge, 'projet', p_projet, 'automatique', 'actif', p_par, 'équipe du projet')
  ON CONFLICT DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.equipe_vers_badges()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_projet uuid;
BEGIN
  SELECT projet_id INTO v_projet FROM public.chantiers WHERE id = COALESCE(NEW.chantier_id, OLD.chantier_id);
  IF v_projet IS NULL THEN RETURN NULL; END IF;
  IF TG_OP = 'DELETE' THEN
    -- Quitter l'équipe retire l'accès donné par un badge d'équipe sur ce projet (même s'il avait été posé à la main).
    UPDATE public.badge_attributions SET statut = 'expire', fin = now()
    WHERE personne_id = OLD.personne_id AND portee_type = 'projet' AND portee_id = v_projet
      AND badge_code IN ('referent_mission', 'membre_equipe', 'animateur_gt') AND statut IN ('actif', 'propose');
  ELSE
    PERFORM public.equiper_membre_projet(v_projet, NEW.personne_id, NEW.role, NEW.ajoute_par);
  END IF;
  RETURN NULL;
END;
$$;

DROP FUNCTION IF EXISTS public.verifier_modalites(jsonb);
DROP TRIGGER chantier_membres_badges ON public.chantier_membres;
ALTER TABLE public.chantier_membres DROP COLUMN droit, DROP COLUMN lecture_cadre;
CREATE TRIGGER chantier_membres_badges AFTER INSERT OR UPDATE OF role OR DELETE ON public.chantier_membres
  FOR EACH ROW EXECUTE FUNCTION public.equipe_vers_badges();
ALTER TABLE public.chantiers DROP CONSTRAINT IF EXISTS chantiers_adhesion_check;
UPDATE public.chantiers SET adhesion = 'validation' WHERE adhesion IN ('sous_validation', 'ferme');
ALTER TABLE public.chantiers ALTER COLUMN adhesion SET DEFAULT 'validation';
ALTER TABLE public.chantiers ADD CONSTRAINT chantiers_adhesion_check CHECK (adhesion IN ('validation', 'ouvert'));
UPDATE public.reglages_chantiers SET valeur = '400' WHERE cle = 'intention_longueur_max';
UPDATE public.reglages_chantiers SET valeur = '"garde"' WHERE cle = 'acces_sans_dernier_cadre';
