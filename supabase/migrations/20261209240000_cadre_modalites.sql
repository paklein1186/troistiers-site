-- Cadre pour rejoindre : rubriques, mode d'entrée, droits des membres (décisions de PA du 8/12, option B : le cadre sert à
-- entrer dans le projet ; l'enveloppe et le partage de la valeur se décident dans le contrat de la quête sur ChangeTheGame).
--   1. Intention : 300 caractères au plus (contrôlé par la base).
--   2. Mode d'entrée par chantier : ouvert, sous_validation (ex-« validation »), ferme (invitations seulement).
--   3. Droits des membres : édition par défaut, lecture réglable par le référent ; badge de projet « Lecture » (N4, lire seulement).
--   4. Nouvelle version du cadre : les parties prenantes qui ne l'ont pas acceptée passent en lecture seule jusqu'à l'accepter.
--   5. Rubriques du cadre contrôlées (engagements, enveloppe, confidentialité, type de groupe).

-- 1.
UPDATE public.reglages_chantiers SET valeur = '300', note = 'Longueur maximale de l''intention pour rejoindre (décision de PA du 8/12 : 300 caractères).'
WHERE cle = 'intention_longueur_max';
UPDATE public.reglages_chantiers SET valeur = '"lecture"', note = 'Un membre qui n''a pas accepté le dernier cadre garde son accès en lecture seule (décision de PA du 8/12).'
WHERE cle = 'acces_sans_dernier_cadre';

-- 2.
ALTER TABLE public.chantiers DROP CONSTRAINT IF EXISTS chantiers_adhesion_check;
UPDATE public.chantiers SET adhesion = 'sous_validation' WHERE adhesion = 'validation';
ALTER TABLE public.chantiers ALTER COLUMN adhesion SET DEFAULT 'sous_validation';
ALTER TABLE public.chantiers ADD CONSTRAINT chantiers_adhesion_check CHECK (adhesion IN ('ouvert', 'sous_validation', 'ferme'));

-- 3.
INSERT INTO public.badge_types (code, famille, libelle, niveau, droits, maitre)
VALUES ('lecteur_projet', 'contextuel', 'Lecture (équipe du projet)', 4, '{lire}', 'trois_tiers')
ON CONFLICT (code) DO NOTHING;
ALTER TABLE public.chantier_membres
  ADD COLUMN droit text NOT NULL DEFAULT 'edition' CHECK (droit IN ('edition', 'lecture')),
  ADD COLUMN lecture_cadre boolean NOT NULL DEFAULT false;   -- en lecture parce qu'il n'a pas accepté le dernier cadre

CREATE OR REPLACE FUNCTION public.equiper_membre_projet(p_projet uuid, p_personne uuid, p_role text, p_par uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_droit text := (SELECT m.droit FROM public.chantier_membres m JOIN public.chantiers c ON c.id = m.chantier_id
                         WHERE c.projet_id = p_projet AND m.personne_id = p_personne LIMIT 1);
        v_badge text := CASE WHEN p_role = 'referent' THEN 'referent_mission'
                             WHEN v_droit = 'lecture' THEN 'lecteur_projet' ELSE 'membre_equipe' END;
BEGIN
  IF p_projet IS NULL OR p_personne IS NULL THEN RETURN; END IF;
  -- Les autres badges posés par l'équipe sur ce projet tombent (rôle ou droit changé).
  UPDATE public.badge_attributions SET statut = 'expire', fin = now()
  WHERE personne_id = p_personne AND portee_type = 'projet' AND portee_id = p_projet
    AND badge_code IN ('referent_mission', 'membre_equipe', 'lecteur_projet') AND badge_code <> v_badge
    AND statut = 'actif' AND source = 'automatique' AND motif = 'équipe du projet';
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
    UPDATE public.badge_attributions SET statut = 'expire', fin = now()
    WHERE personne_id = OLD.personne_id AND portee_type = 'projet' AND portee_id = v_projet
      AND badge_code IN ('referent_mission', 'membre_equipe', 'animateur_gt', 'lecteur_projet') AND statut IN ('actif', 'propose');
  ELSE
    PERFORM public.equiper_membre_projet(v_projet, NEW.personne_id, NEW.role, NEW.ajoute_par);
  END IF;
  RETURN NULL;
END;
$$;
DROP TRIGGER chantier_membres_badges ON public.chantier_membres;
CREATE TRIGGER chantier_membres_badges AFTER INSERT OR UPDATE OF role, droit OR DELETE ON public.chantier_membres
  FOR EACH ROW EXECUTE FUNCTION public.equipe_vers_badges();

-- Le référent (ou la coordination) règle le droit d'une partie prenante ; le référent garde toujours l'édition.
CREATE FUNCTION public.regler_droit_membre(p_projet uuid, p_personne uuid, p_droit text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_chantier uuid := public.chantier_du_projet(p_projet);
        v_acteur uuid;
BEGIN
  IF v_chantier IS NULL THEN RAISE EXCEPTION 'ce projet n''a pas encore d''équipe' USING ERRCODE = 'check_violation'; END IF;
  v_acteur := public.exiger_rang_chantier(p_acteur, v_chantier, 3);
  IF p_droit NOT IN ('edition', 'lecture') THEN RAISE EXCEPTION 'droit inconnu' USING ERRCODE = 'check_violation'; END IF;
  UPDATE public.chantier_membres SET droit = p_droit, lecture_cadre = false
  WHERE chantier_id = v_chantier AND personne_id = p_personne AND role = 'partie_prenante';
  IF NOT FOUND THEN RAISE EXCEPTION 'pas une partie prenante de ce projet' USING ERRCODE = 'check_violation'; END IF;
  PERFORM public.noter(v_acteur, 'humain', 'droit_membre', 'chantier', v_chantier::text, NULL,
                       jsonb_build_object('personne', p_personne, 'droit', p_droit));
END;
$$;

-- 5. Rubriques du cadre : les choix fermés sont contrôlés, les notes libres limitées.
CREATE FUNCTION public.verifier_modalites(p jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF jsonb_typeof(COALESCE(p, '{}'::jsonb)) <> 'object' THEN RAISE EXCEPTION 'modalités mal formées' USING ERRCODE = 'check_violation'; END IF;
  IF p ? 'reunions' AND p ->> 'reunions' NOT IN ('aucune', 'ponctuelles', 'regulieres') THEN
    RAISE EXCEPTION 'engagement aux réunions inconnu' USING ERRCODE = 'check_violation'; END IF;
  IF p ? 'enveloppe' AND p ->> 'enveloppe' NOT IN ('absente', 'prevue') THEN
    RAISE EXCEPTION 'enveloppe : absente ou prévue' USING ERRCODE = 'check_violation'; END IF;
  IF p ? 'confidentialite_niveau' AND p ->> 'confidentialite_niveau' NOT IN ('ouverte', 'interne', 'intime') THEN
    RAISE EXCEPTION 'confidentialité inconnue' USING ERRCODE = 'check_violation'; END IF;
  IF p ? 'type_groupe' AND p ->> 'type_groupe' NOT IN ('transparent', 'semi_transparent', 'ferme') THEN
    RAISE EXCEPTION 'type de groupe inconnu' USING ERRCODE = 'check_violation'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_each_text(p) e WHERE length(e.value) > 2000) THEN
    RAISE EXCEPTION 'une rubrique dépasse 2000 caractères' USING ERRCODE = 'check_violation'; END IF;
END;
$$;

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
    intention = CASE WHEN p_intention IS NULL THEN intention ELSE public.intention_valide(p_intention) END,
    droit = CASE WHEN lecture_cadre THEN 'edition' ELSE droit END, lecture_cadre = false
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
  IF c.adhesion = 'ferme' THEN
    RAISE EXCEPTION 'ce projet est fermé : on y entre seulement sur invitation du référent ou de la coordination' USING ERRCODE = 'check_violation';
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
  IF p_adhesion NOT IN ('ouvert', 'sous_validation', 'ferme') THEN
    RAISE EXCEPTION 'mode d''entrée inconnu' USING ERRCODE = 'check_violation';
  END IF;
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
    'adhesion', c.adhesion,
    'cadre_version', (SELECT max(version) FROM public.chantier_cadres WHERE chantier_id = v_chantier),
    'membres', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', m.personne_id, 'nom', p.nom, 'role', m.role,
                                                             'intention', m.intention, 'ajoute_le', m.ajoute_le,
                                                             'droit', m.droit, 'lecture_cadre', m.lecture_cadre,
                                                             'cadre_version', m.cadre_version)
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

REVOKE ALL ON FUNCTION public.regler_droit_membre(uuid, uuid, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.regler_droit_membre(uuid, uuid, text, uuid) TO authenticated, service_role;
