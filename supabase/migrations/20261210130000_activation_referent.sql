-- Activation d'une quête par le référent (décision de PA du 8/12 : option B). Le ou la référent·e du projet peut créer
-- la quête une fois le cadre publié (mêmes conditions que la coordination : projet qualifié, cadre publié, visibilité
-- jamais plus ouverte que le gradient) ; ChangeTheGame l'accepte sur l'attestation du site (« referent »: true,
-- changethegame#96). La coordination est prévenue et garde un veto : suspendre (la quête redevient un brouillon privé
-- sur ChangeTheGame, réversible) ou archiver (retirée pour de bon). Pendant un veto, plus aucun geste vers la quête.

ALTER TABLE public.chantiers
  ADD COLUMN active_comme text CHECK (active_comme IN ('coordination', 'referent')),
  ADD COLUMN quete_veto text CHECK (quete_veto IN ('suspendue', 'archivee')),
  ADD COLUMN quete_veto_le timestamptz,
  ADD COLUMN quete_veto_par uuid REFERENCES public.personnes(id) ON DELETE SET NULL,
  ADD COLUMN quete_veto_motif text;
UPDATE public.chantiers SET active_comme = 'coordination' WHERE active_le IS NOT NULL AND active_comme IS NULL;

-- Qui peut activer : la coordination (et le serveur) → « coordination » ; le ou la référent·e du chantier → « referent » ;
-- personne d'autre (null).
CREATE FUNCTION public.qui_active_quete(p_acteur uuid, p_chantier uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN p_chantier IS NULL THEN NULL
              WHEN public.rang_appelant(p_acteur, p_chantier) >= 4 THEN 'coordination'
              WHEN public.rang_appelant(p_acteur, p_chantier) = 3 THEN 'referent' END;
$$;

-- Activation : ouverte au référent (le reste à l'identique).
CREATE OR REPLACE FUNCTION public.activation_quete(p_projet uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_chantier uuid;
  c public.chantiers;
  p public.projets;
  k public.chantier_cadres;
  v_face jsonb;
  v_vis jsonb;
  v_manques text[] := '{}';
  v_referent jsonb;
  v_par text;
BEGIN
  SELECT * INTO p FROM public.projets WHERE id = p_projet;
  IF NOT FOUND THEN RETURN NULL; END IF;
  v_chantier := public.chantier_du_projet(p_projet);
  v_par := public.qui_active_quete(p_acteur, v_chantier);
  IF v_par IS NULL THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT * INTO c FROM public.chantiers WHERE id = v_chantier;
  SELECT * INTO k FROM public.chantier_cadres WHERE chantier_id = v_chantier ORDER BY version DESC LIMIT 1;
  v_face := public.face_ctg(p_projet);
  -- Visibilité déduite du gradient (le type de groupe la règle à chaque publication du cadre) ; un projet sensible
  -- (groupe fermé, socle) ne peut devenir qu'une quête réservée à son équipe (1A du 4/12), jamais publique.
  v_vis := CASE WHEN jsonb_typeof(v_face -> 'visibilite') = 'object' THEN v_face -> 'visibilite' ELSE '{"mode": "equipe"}'::jsonb END;

  SELECT jsonb_build_object('id', pe.id, 'nom', pe.nom) INTO v_referent
  FROM public.chantier_membres m JOIN public.personnes pe ON pe.id = m.personne_id
  WHERE m.chantier_id = v_chantier AND m.role = 'referent';

  IF c.id IS NULL THEN v_manques := array_append(v_manques, 'le projet n''a pas encore de fiche de chantier');
  ELSE
    IF c.statut <> 'qualifie' THEN v_manques := array_append(v_manques, 'le projet doit être qualifié par la coordination'); END IF;
    IF v_referent IS NULL AND NOT c.referent_vacant THEN
      v_manques := array_append(v_manques, 'désigner un·e référent·e (ou « vacant, coordination »)');
    END IF;
  END IF;
  IF k.version IS NULL THEN v_manques := array_append(v_manques, 'publier le cadre pour rejoindre'); END IF;

  RETURN jsonb_build_object(
    'projet', p.id, 'titre_projet', p.titre, 'chantier', c.id, 'type', c.type, 'statut', c.statut,
    'quete', COALESCE(c.ctg_quest_id, p.ctg_quete_id), 'active_le', c.active_le, 'par', v_par,
    'active_par', (SELECT nom FROM public.personnes WHERE id = c.active_par), 'active_comme', c.active_comme,
    'veto', c.quete_veto, 'veto_le', c.quete_veto_le, 'veto_motif', c.quete_veto_motif,
    'veto_par', (SELECT nom FROM public.personnes WHERE id = c.quete_veto_par),
    'manques', to_jsonb(v_manques),
    'referent', v_referent, 'referent_vacant', COALESCE(c.referent_vacant, false),
    'face', jsonb_build_object(
      'titre', v_face ->> 'titre', 'resume', v_face ->> 'resume', 'resume_valide', v_face ->> 'resume' IS NOT NULL,
      'nature', v_face ->> 'nature', 'statut', COALESCE(v_face ->> 'statut', 'OPEN'),
      'etiquettes', COALESCE(v_face -> 'etiquettes', '[]'::jsonb), 'lien_retour', v_face ->> 'lien_retour'),
    'visibilite', v_vis, 'sensibilite', p.sensibilite,
    'classe', (SELECT q.code_ctg FROM public.classes_quete q WHERE q.code = public.classe_projet(p)),
    'cadre', CASE WHEN k.version IS NULL THEN NULL ELSE jsonb_build_object(
      'version', k.version, 'intention', k.intention, 'modalites', k.modalites, 'publie_le', k.publie_le) END,
    'reperes', public.reperes_projet(p_projet),
    'organisations', COALESCE((
      SELECT jsonb_agg(DISTINCT jsonb_build_object('cible', a.cible, 'id', a.cible_id, 'nom', COALESCE(a.cible_nom, a.libelle),
                                                   'role', o ->> 'role'))
      FROM public.alias_entites a, jsonb_array_elements(a.occurrences) o
      WHERE a.statut = 'valide' AND a.type_entite = 'organisation' AND o ->> 'projet' = p_projet::text), '[]'::jsonb),
    'besoins', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('id', b.id, 'titre', b.titre, 'description', b.description,
                                          'categorie', b.categorie, 'public', b.public) ORDER BY b.cree_le)
      FROM public.besoins_projet b
      WHERE b.projet_id = p_projet AND NOT b.supprime AND b.statut = 'OPEN' AND b.verse_ctg_le IS NULL), '[]'::jsonb),
    -- Niveau proposé sur la quête : référent → lead ; édition → équipe ; lecture seule → suivi (en attendant la
    -- « lecture seule » de CTG). La coordination n'y figure pas : elle est admin de la guilde.
    'personnes', COALESCE((
      SELECT jsonb_agg(jsonb_build_object('id', pe.id, 'nom', pe.nom, 'role', m.role, 'droit', m.droit,
                                          'intention', m.intention, 'cadre_version', m.cadre_version, 'informe_le', m.informe_le,
                                          'niveau', CASE WHEN m.role = 'referent' THEN 'lead' WHEN m.droit = 'lecture' THEN 'suivi' ELSE 'equipe' END)
                       ORDER BY m.role DESC, pe.nom)
      FROM public.chantier_membres m JOIN public.personnes pe ON pe.id = m.personne_id
      WHERE m.chantier_id = v_chantier), '[]'::jsonb));
END;
$$;

CREATE OR REPLACE FUNCTION public.enregistrer_activation_quete(p_projet uuid, p_quete uuid, p_besoins uuid[], p_personnes uuid[],
                                                    p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_chantier uuid := public.chantier_du_projet(p_projet);
  v_autre text;
  v_par text := public.qui_active_quete(p_acteur, v_chantier);
BEGIN
  IF v_par IS NULL THEN
    RAISE EXCEPTION 'réservé au référent du projet et à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF p_quete IS NULL OR v_chantier IS NULL THEN
    RAISE EXCEPTION 'projet ou quête introuvable' USING ERRCODE = 'check_violation';
  END IF;
  SELECT titre INTO v_autre FROM public.projets WHERE ctg_quete_id = p_quete AND id <> p_projet;
  IF v_autre IS NULL THEN SELECT titre INTO v_autre FROM public.chantiers WHERE ctg_quest_id = p_quete AND id <> v_chantier; END IF;
  IF v_autre IS NOT NULL THEN
    RAISE EXCEPTION 'cette quête est déjà reliée à « % »', v_autre USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.chantiers SET ctg_quest_id = p_quete, active_le = COALESCE(active_le, now()),
         active_par = COALESCE(active_par, v_acteur),
         active_comme = COALESCE(active_comme, v_par), maj_le = now() WHERE id = v_chantier;
  UPDATE public.projets SET ctg_quete_id = p_quete, ctg_publie_le = COALESCE(ctg_publie_le, now()) WHERE id = p_projet;
  UPDATE public.besoins_projet SET verse_ctg_le = now() WHERE projet_id = p_projet AND id = ANY (COALESCE(p_besoins, '{}'));
  UPDATE public.chantier_membres SET informe_le = COALESCE(informe_le, now())
  WHERE chantier_id = v_chantier AND personne_id = ANY (COALESCE(p_personnes, '{}'));
  PERFORM public.noter(v_acteur, 'humain', 'quete_activee', 'projet', p_projet::text, NULL,
                       jsonb_build_object('quete', p_quete, 'par', v_par, 'besoins', COALESCE(cardinality(p_besoins), 0),
                                          'personnes', COALESCE(cardinality(p_personnes), 0)));
  RETURN p_quete;
END;
$$;

-- Veto de la coordination sur une quête activée : suspendre, reprendre (après une suspension) ou archiver. Le site
-- appelle ChangeTheGame (withdraw / update) puis enregistre ici ; renvoie la quête et le projet.
CREATE FUNCTION public.veto_quete(p_projet uuid, p_decision text, p_motif text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.exiger_coordination(p_acteur);
  c public.chantiers;
BEGIN
  SELECT * INTO c FROM public.chantiers WHERE id = public.chantier_du_projet(p_projet) FOR UPDATE;
  IF c.id IS NULL OR c.ctg_quest_id IS NULL OR c.active_le IS NULL THEN
    RAISE EXCEPTION 'ce projet n''a pas de quête activée depuis le site' USING ERRCODE = 'check_violation';
  END IF;
  IF p_decision NOT IN ('suspendre', 'reprendre', 'archiver') THEN RAISE EXCEPTION 'décision inconnue' USING ERRCODE = 'check_violation'; END IF;
  IF c.quete_veto = 'archivee' THEN RAISE EXCEPTION 'quête archivée : plus de changement possible' USING ERRCODE = 'check_violation'; END IF;
  IF p_decision = 'reprendre' AND c.quete_veto IS DISTINCT FROM 'suspendue' THEN
    RAISE EXCEPTION 'la quête n''est pas suspendue' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.chantiers SET quete_veto = CASE p_decision WHEN 'suspendre' THEN 'suspendue' WHEN 'archiver' THEN 'archivee' END,
         quete_veto_le = now(), quete_veto_par = v_acteur, quete_veto_motif = left(nullif(trim(p_motif), ''), 500), maj_le = now()
  WHERE id = c.id;
  PERFORM public.noter(v_acteur, 'humain', 'quete_' || p_decision, 'projet', p_projet::text, NULL,
                       jsonb_build_object('quete', c.ctg_quest_id, 'motif', left(p_motif, 500)));
  RETURN jsonb_build_object('quete', c.ctg_quest_id, 'projet', p_projet);
END;
$$;

-- Pendant un veto, la quête ne reçoit plus de gestes (mises à jour, besoins, personnes).
CREATE OR REPLACE FUNCTION public.quete_active_du_projet(p_projet uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.ctg_quest_id FROM public.chantiers c
  WHERE c.projet_id = p_projet AND c.active_le IS NOT NULL AND c.ctg_quest_id IS NOT NULL AND c.statut <> 'ecarte'
    AND c.quete_veto IS NULL
  ORDER BY c.cree_le DESC LIMIT 1;
$$;

-- Personnes de la coordination, prévenues quand un·e référent·e active une quête (notification ChangeTheGame).
CREATE FUNCTION public.coordination_a_prevenir()
RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(array_agg(id ORDER BY id), '{}') FROM public.personnes WHERE public.niveau_reseau(id) >= 5;
$$;

-- Quêtes activées par un·e référent·e (30 derniers jours) et quêtes sous veto : vue de la coordination.
CREATE FUNCTION public.quetes_activees(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN COALESCE((SELECT jsonb_agg(jsonb_build_object('projet', c.projet_id, 'titre', p.titre, 'quete', c.ctg_quest_id,
      'active_le', c.active_le, 'active_comme', c.active_comme, 'active_par', (SELECT nom FROM public.personnes WHERE id = c.active_par),
      'veto', c.quete_veto, 'veto_le', c.quete_veto_le) ORDER BY c.active_le DESC)
    FROM public.chantiers c JOIN public.projets p ON p.id = c.projet_id
    WHERE c.active_le IS NOT NULL AND c.ctg_quest_id IS NOT NULL
      AND (c.quete_veto IS NOT NULL OR (c.active_comme = 'referent' AND c.active_le > now() - interval '30 days'))), '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.qui_active_quete(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.coordination_a_prevenir() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.coordination_a_prevenir() TO service_role;
REVOKE ALL ON FUNCTION public.veto_quete(uuid, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.quetes_activees(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.veto_quete(uuid, text, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.quetes_activees(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.quete_active_du_projet(uuid) TO service_role;
