-- Salle d'attente des Champs (étape 1 du parcours Champs → Projets → Quêtes, décision de PA du 8/12).
--
-- Un champ est ce que le Pilote détecte. Ici, chaque mission de la copie du Pilote (projets.source_pilote) qui n'a pas
-- encore de chantier entre dans la salle d'attente comme un signal (source « import », provenance « pilote », origine =
-- référence de la mission), avec une proposition : type déduit de la famille, niveau d'affichage (sensible si la mission
-- l'est, sinon « parties prenantes », le niveau de sortie prévu par le handbook). Rien n'est consultable hors coordination.
--
-- La coordination tranche chaque champ :
--   - « En faire un projet » (qualifier_champ) : chantier qualifié, relié à la mission (projet_id), signal rattaché ;
--   - « Rattacher » à un projet existant (traiter_signal, déjà en place) ;
--   - « Écarter » (traiter_signal sans chantier). Un champ écarté ne revient pas.
-- Les apports « Nourrir le Pilote » en accès général arrivent dans la même salle.

-- Type de chantier proposé d'après la famille du Pilote.
CREATE FUNCTION public.type_depuis_famille(p_famille text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN p_famille IS NULL THEN NULL
    WHEN p_famille = 'gt-pistes' THEN 'piste'
    WHEN p_famille LIKE 'gt-%' THEN 'gt'
    WHEN p_famille LIKE 'socle-%' THEN 'mission_interne'
    WHEN p_famille LIKE 'coordination-%' THEN 'mission_accompagnants'
  END;
$$;

-- Missions du Pilote sans chantier ni signal : elles deviennent des champs. Idempotent ; renvoie le nombre de nouveaux.
-- Coordination ou serveur.
CREATE FUNCTION public.capter_missions_pilote(p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v int;
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  WITH nouvelles AS (
    INSERT INTO public.signaux (source, titre, contenu, provenance, origine_id, proposition, recu_le)
    SELECT 'import', left(p.titre, 300),
           nullif(concat_ws(E'\n\n', p.fiche ->> 'contexte', p.fiche ->> 'demandes'), ''),
           'pilote', p.ref_externe,
           jsonb_build_object('projet_id', p.id, 'famille', f.code, 'famille_libelle', f.libelle,
                              'type', public.type_depuis_famille(f.code),
                              'niveau', CASE WHEN p.sensibilite = 'sensible' THEN 'sensible' ELSE 'parties_prenantes' END,
                              'territoire', p.territoire, 'source_pilote', p.source_pilote),
           COALESCE(p.cree_le, now())
    FROM public.projets p
    LEFT JOIN public.pilote_familles f ON f.code = public.famille_mission(p.source_pilote, p)
    WHERE p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL AND p.ref_externe IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.chantiers c
                      WHERE c.projet_id = p.id OR (c.provenance = 'pilote' AND c.origine_id = p.ref_externe))
    ON CONFLICT (provenance, origine_id) DO NOTHING
    RETURNING 1)
  SELECT count(*) INTO v FROM nouvelles;
  RETURN v;
END;
$$;

-- La salle d'attente des Champs : champs en attente (avec la mission, si elle existe encore) et les projets auxquels on
-- peut les rattacher. Coordination seule.
CREATE FUNCTION public.salle_champs(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN jsonb_build_object(
    'champs', (SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', s.id, 'source', s.source, 'titre', s.titre, 'contenu', left(s.contenu, 1200), 'lien', s.lien,
        'recu_le', s.recu_le, 'provenance', s.provenance, 'origine_id', s.origine_id,
        'auteur', a.nom, 'proposition', s.proposition, 'confiance', s.confiance,
        'suggestion', s.chantier_suggere, 'suggestion_titre', cs.titre,
        'mission_existe', CASE WHEN s.proposition ? 'projet_id'
                               THEN EXISTS (SELECT 1 FROM public.projets p WHERE p.id = (s.proposition ->> 'projet_id')::uuid) END)
        ORDER BY s.proposition ->> 'famille' NULLS LAST, s.titre), '[]'::jsonb)
      FROM public.signaux s
      LEFT JOIN public.personnes a ON a.id = s.auteur_id
      LEFT JOIN public.chantiers cs ON cs.id = s.chantier_suggere
      WHERE s.statut = 'en_attente'),
    'projets', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', c.id, 'titre', c.titre, 'type', c.type) ORDER BY c.titre), '[]'::jsonb)
      FROM public.chantiers c WHERE c.statut IN ('qualifie', 'en_sommeil')),
    'ecartes', (SELECT count(*) FROM public.signaux WHERE statut = 'ecarte'),
    'qualifies', (SELECT count(*) FROM public.chantiers WHERE statut <> 'ecarte'));
END;
$$;

-- Nombre de champs qui attendent (menu de la coordination), y compris les missions pas encore captées.
CREATE FUNCTION public.nb_champs(p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT count(*) FROM public.signaux WHERE statut = 'en_attente')
       + (SELECT count(*) FROM public.projets p
          WHERE p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL AND p.ref_externe IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM public.signaux s WHERE s.provenance = 'pilote' AND s.origine_id = p.ref_externe)
            AND NOT EXISTS (SELECT 1 FROM public.chantiers c
                            WHERE c.projet_id = p.id OR (c.provenance = 'pilote' AND c.origine_id = p.ref_externe)));
END;
$$;

-- « En faire un projet » : chantier qualifié à partir d'un champ (titre, type, niveau d'affichage choisis par la
-- coordination ; vides = proposition du Pilote). La mission du Pilote reste liée (projet_id). Renvoie le chantier.
CREATE FUNCTION public.qualifier_champ(p_signal uuid, p_titre text DEFAULT NULL, p_type text DEFAULT NULL,
                                       p_niveau text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        s public.signaux;
        v_projet uuid;
        v_id uuid;
BEGIN
  SELECT * INTO s FROM public.signaux WHERE id = p_signal FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'champ inconnu' USING ERRCODE = 'no_data_found'; END IF;
  IF s.statut <> 'en_attente' THEN RAISE EXCEPTION 'champ déjà traité' USING ERRCODE = 'check_violation'; END IF;
  v_projet := (SELECT id FROM public.projets WHERE id = nullif(s.proposition ->> 'projet_id', '')::uuid);
  INSERT INTO public.chantiers (titre, type, type_confirme, statut, niveau_affichage, synthese, provenance, origine_id,
                                projet_id, qualifie_par, qualifie_le, cree_par)
  VALUES (left(COALESCE(nullif(trim(p_titre), ''), nullif(trim(s.titre), ''), 'Champ sans titre'), 200),
          COALESCE(p_type, s.proposition ->> 'type'), COALESCE(p_type, s.proposition ->> 'type') IS NOT NULL, 'qualifie',
          COALESCE(p_niveau, s.proposition ->> 'niveau', 'parties_prenantes'), s.contenu,
          CASE WHEN s.provenance = 'pilote' THEN 'pilote' ELSE 'signal' END,
          COALESCE(s.origine_id, s.id::text), v_projet, v_acteur, now(), v_acteur)
  RETURNING id INTO v_id;
  PERFORM public.traiter_signal(p_signal, v_id, p_acteur);
  PERFORM public.noter(v_acteur, 'humain', 'champ_qualifie', 'chantier', v_id::text, NULL,
                       jsonb_build_object('signal', p_signal, 'type', p_type, 'niveau', p_niveau));
  RETURN v_id;
END;
$$;

-- Remettre un champ écarté dans la salle (erreur de clic). Coordination.
CREATE FUNCTION public.reprendre_champ(p_signal uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
BEGIN
  UPDATE public.signaux SET statut = 'en_attente', traite_par = NULL, traite_le = NULL
  WHERE id = p_signal AND statut = 'ecarte';
  IF NOT FOUND THEN RAISE EXCEPTION 'champ non écarté' USING ERRCODE = 'no_data_found'; END IF;
  PERFORM public.noter(v_acteur, 'humain', 'champ_repris', 'signal', p_signal::text, NULL, NULL);
END;
$$;

-- Champs écartés (pour les reprendre). Coordination.
CREATE FUNCTION public.champs_ecartes(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', s.id, 'titre', s.titre, 'le', s.traite_le) ORDER BY s.traite_le DESC), '[]'::jsonb)
          FROM public.signaux s WHERE s.statut = 'ecarte');
END;
$$;

REVOKE ALL ON FUNCTION public.type_depuis_famille(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.capter_missions_pilote(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.salle_champs(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.nb_champs(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.qualifier_champ(uuid, text, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reprendre_champ(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.champs_ecartes(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.capter_missions_pilote(uuid), public.salle_champs(uuid), public.nb_champs(uuid),
  public.qualifier_champ(uuid, text, text, text, uuid), public.reprendre_champ(uuid, uuid), public.champs_ecartes(uuid)
  TO authenticated, service_role;
