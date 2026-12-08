-- Activation d'une quête, création réelle réservée à la coordination (décision de PA du 8/12, soir).
-- Le « pont intermédiaire » : un écran pré-rempli de tout ce que le projet sait (titre, résumé ou intention du cadre,
-- nature, classe, visibilité déduite du type de groupe, territoires, lieux, organisations, besoins, parties prenantes),
-- relu par la coordination avant de créer la quête dans la guilde (guild-quest-sync « create », au nom de la personne).
-- Après création, la base ne garde que l'identifiant de la quête (chantiers.ctg_quest_id, projets.ctg_quete_id) ;
-- les besoins versés sont marqués (ils vivent ensuite sur la quête, lus en direct : option C du 8/12).
-- Le cadre n'est pas encore versé comme contrat (bug des signataires côté CTG) : l'écran le donne à recopier.

ALTER TABLE public.besoins_projet ADD COLUMN verse_ctg_le timestamptz;   -- versé dans la quête à l'activation
ALTER TABLE public.chantiers ADD COLUMN active_le timestamptz,           -- quête créée depuis le site
                             ADD COLUMN active_par uuid REFERENCES public.personnes(id);

-- Tout ce qu'il faut pour relire l'activation (coordination seule).
CREATE FUNCTION public.activation_quete(p_projet uuid, p_acteur uuid DEFAULT NULL)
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
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  SELECT * INTO p FROM public.projets WHERE id = p_projet;
  IF NOT FOUND THEN RETURN NULL; END IF;
  v_chantier := public.chantier_du_projet(p_projet);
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
    'quete', COALESCE(c.ctg_quest_id, p.ctg_quete_id), 'active_le', c.active_le,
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

-- La quête est créée : la base garde son identifiant, note les besoins versés et les personnes prévenues.
CREATE FUNCTION public.enregistrer_activation_quete(p_projet uuid, p_quete uuid, p_besoins uuid[], p_personnes uuid[],
                                                    p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.exiger_coordination(p_acteur);
  v_chantier uuid := public.chantier_du_projet(p_projet);
  v_autre text;
BEGIN
  IF p_quete IS NULL OR v_chantier IS NULL THEN
    RAISE EXCEPTION 'projet ou quête introuvable' USING ERRCODE = 'check_violation';
  END IF;
  SELECT titre INTO v_autre FROM public.projets WHERE ctg_quete_id = p_quete AND id <> p_projet;
  IF v_autre IS NULL THEN SELECT titre INTO v_autre FROM public.chantiers WHERE ctg_quest_id = p_quete AND id <> v_chantier; END IF;
  IF v_autre IS NOT NULL THEN
    RAISE EXCEPTION 'cette quête est déjà reliée à « % »', v_autre USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.chantiers SET ctg_quest_id = p_quete, active_le = COALESCE(active_le, now()),
         active_par = COALESCE(active_par, v_acteur), maj_le = now() WHERE id = v_chantier;
  UPDATE public.projets SET ctg_quete_id = p_quete, ctg_publie_le = COALESCE(ctg_publie_le, now()) WHERE id = p_projet;
  UPDATE public.besoins_projet SET verse_ctg_le = now() WHERE projet_id = p_projet AND id = ANY (COALESCE(p_besoins, '{}'));
  UPDATE public.chantier_membres SET informe_le = COALESCE(informe_le, now())
  WHERE chantier_id = v_chantier AND personne_id = ANY (COALESCE(p_personnes, '{}'));
  PERFORM public.noter(v_acteur, 'humain', 'quete_activee', 'projet', p_projet::text, NULL,
                       jsonb_build_object('quete', p_quete, 'besoins', COALESCE(cardinality(p_besoins), 0),
                                          'personnes', COALESCE(cardinality(p_personnes), 0)));
  RETURN p_quete;
END;
$$;

REVOKE ALL ON FUNCTION public.activation_quete(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.enregistrer_activation_quete(uuid, uuid, uuid[], uuid[], uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.activation_quete(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enregistrer_activation_quete(uuid, uuid, uuid[], uuid[], uuid) TO authenticated, service_role;
