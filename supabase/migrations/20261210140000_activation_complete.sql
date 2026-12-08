-- Activation complète (ChangeTheGame, 9/12 : changethegame#99) : à la création de la quête, le site verse aussi le cadre
-- (CTG en fait un contrat en brouillon), les territoires, lieux et organisations reliés (identifiants CTG seulement ;
-- l'entité donne son accord sur CTG), puis l'intention et la version du cadre acceptée de chaque partie prenante.
-- Pour une quête activée avant : cadre_push et liens_push, une fois. L'écran a besoin des personnes pressenties, du mode
-- d'entrée et de la date d'acceptation du cadre ; la base note ce qui a été versé.

ALTER TABLE public.chantiers ADD COLUMN ctg_cadre_verse_le timestamptz, ADD COLUMN ctg_liens_verses_le timestamptz;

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
      'version', k.version, 'intention', k.intention, 'modalites', k.modalites, 'publie_le', k.publie_le,
      'pressenties', k.pressenties) END,
    'mode_entree', c.adhesion, 'cadre_verse_le', c.ctg_cadre_verse_le, 'liens_verses_le', c.ctg_liens_verses_le,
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
                                          'intention', m.intention, 'cadre_version', m.cadre_version, 'cadre_accepte_le', m.cadre_accepte_le, 'informe_le', m.informe_le,
                                          'niveau', CASE WHEN m.role = 'referent' THEN 'lead' WHEN m.droit = 'lecture' THEN 'suivi' ELSE 'equipe' END)
                       ORDER BY m.role DESC, pe.nom)
      FROM public.chantier_membres m JOIN public.personnes pe ON pe.id = m.personne_id
      WHERE m.chantier_id = v_chantier), '[]'::jsonb));
END;
$$;

-- Le site note ce qu'il a versé dans la quête (« cadre » ou « liens ») ; une fois versé, on ne le renvoie plus.
CREATE FUNCTION public.noter_versement_ctg(p_projet uuid, p_quoi text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF p_quoi NOT IN ('cadre', 'liens') THEN RAISE EXCEPTION 'versement inconnu' USING ERRCODE = 'check_violation'; END IF;
  UPDATE public.chantiers SET ctg_cadre_verse_le = CASE WHEN p_quoi = 'cadre' THEN COALESCE(ctg_cadre_verse_le, now()) ELSE ctg_cadre_verse_le END,
         ctg_liens_verses_le = CASE WHEN p_quoi = 'liens' THEN COALESCE(ctg_liens_verses_le, now()) ELSE ctg_liens_verses_le END
  WHERE id = public.chantier_du_projet(p_projet);
END;
$$;
REVOKE ALL ON FUNCTION public.noter_versement_ctg(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.noter_versement_ctg(uuid, text) TO service_role;
