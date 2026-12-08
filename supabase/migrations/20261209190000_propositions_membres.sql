-- Propositions des membres dans la salle d'attente (décision de PA du 8/12, option A : une seule liste de projets).
-- « Proposer un projet » sur troistiers.space ne crée plus de projet directement : la proposition devient un champ,
-- signé et horodaté, que la coordination qualifie (en faire un projet), rattache ou écarte. Réservé aux membres qui
-- cotisent (N2), comme avant. Types : ceux du handbook (groupe de travail, mission interne, mission avec
-- accompagnant·es, piste, opportunité). Quand la proposition devient un projet, son autrice ou auteur en devient
-- partie prenante (la coordination pourra changer cela à la désignation).

CREATE FUNCTION public.proposer_champ(p_titre text, p_type text, p_contenu text DEFAULT NULL, p_territoire text DEFAULT NULL,
                                      p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_le timestamptz := now();
  v_titre text := left(trim(COALESCE(p_titre, '')), 200);
  v_id uuid;
BEGIN
  IF v_acteur IS NULL OR public.niveau_reseau(v_acteur) < 2 THEN
    RAISE EXCEPTION 'réservé aux membres qui cotisent' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF length(v_titre) < 3 THEN RAISE EXCEPTION 'titre trop court' USING ERRCODE = 'check_violation'; END IF;
  IF p_type IS NOT NULL AND p_type NOT IN ('gt', 'mission_interne', 'mission_accompagnants', 'piste', 'opportunite') THEN
    RAISE EXCEPTION 'type inconnu' USING ERRCODE = 'check_violation';
  END IF;
  IF (SELECT count(*) FROM public.signaux WHERE auteur_id = v_acteur AND provenance = 'proposition'
        AND recu_le > now() - interval '1 day') >= 10 THEN
    RAISE EXCEPTION 'trop de propositions aujourd''hui' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.signaux (source, titre, contenu, auteur_id, recu_le, empreinte, provenance, origine_id, proposition)
  VALUES ('apport_direct', v_titre, nullif(left(trim(COALESCE(p_contenu, '')), 4000), ''), v_acteur, v_le,
          encode(sha256(convert_to(v_acteur::text || '|' || v_le::text || '|' || v_titre || '|' || COALESCE(p_contenu, ''), 'UTF8')), 'hex'),
          'proposition', gen_random_uuid()::text,
          jsonb_strip_nulls(jsonb_build_object('type', p_type, 'territoire', nullif(left(trim(COALESCE(p_territoire, '')), 200), ''),
                                               'niveau', 'parties_prenantes')))
  RETURNING id INTO v_id;
  PERFORM public.noter(v_acteur, 'humain', 'champ_propose', 'signal', v_id::text, NULL, jsonb_build_object('titre', v_titre, 'type', p_type));
  RETURN v_id;
END;
$$;

-- Ses propres propositions et ce qu'elles sont devenues (en attente, devenue projet, rattachée, écartée).
CREATE FUNCTION public.mes_propositions(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', s.id, 'titre', s.titre, 'type', s.proposition ->> 'type',
           'le', s.recu_le, 'statut', s.statut, 'traite_le', s.traite_le,
           'projet', CASE WHEN s.statut = 'rattache' THEN c.titre END,
           'devenue_projet', s.statut = 'rattache' AND c.provenance = 'signal' AND c.origine_id = s.origine_id)
         ORDER BY s.recu_le DESC), '[]'::jsonb)
  FROM public.signaux s LEFT JOIN public.chantiers c ON c.id = s.chantier_id
  WHERE s.provenance = 'proposition' AND s.auteur_id = public.acteur(p_acteur) AND public.acteur(p_acteur) IS NOT NULL;
$$;

-- « En faire un projet » : l'autrice ou l'auteur d'une proposition en devient partie prenante.
CREATE FUNCTION public.proposant_partie_prenante()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_auteur uuid;
BEGIN
  SELECT auteur_id INTO v_auteur FROM public.signaux
  WHERE provenance = 'proposition' AND origine_id = NEW.origine_id AND auteur_id IS NOT NULL;
  IF v_auteur IS NOT NULL THEN
    INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_par)
    VALUES (NEW.id, v_auteur, 'partie_prenante', NEW.cree_par)
    ON CONFLICT (chantier_id, personne_id) DO NOTHING;
  END IF;
  RETURN NULL;
END;
$$;
CREATE TRIGGER chantiers_proposant AFTER INSERT ON public.chantiers
  FOR EACH ROW WHEN (NEW.provenance = 'signal') EXECUTE FUNCTION public.proposant_partie_prenante();

-- « Le projet existe déjà… → Fusionner » (libellé de PA du 8/12, ex-« Rattacher ») : le champ devient la matière du
-- projet ; une quête de CTG devient sa quête s'il n'en a pas ; une mission du Pilote devient sa mission s'il n'en a pas
-- (elle suit alors le projet : vitrine à valider, fiche).
CREATE OR REPLACE FUNCTION public.rattacher_champ(p_signal uuid, p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_chantier uuid := public.chantier_actuel(p_chantier);
        s public.signaux;
        v_quete uuid;
        v_actuelle uuid;
        v_mission uuid;
BEGIN
  SELECT * INTO s FROM public.signaux WHERE id = p_signal FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'champ inconnu' USING ERRCODE = 'no_data_found'; END IF;
  IF s.statut <> 'en_attente' THEN RAISE EXCEPTION 'champ déjà traité' USING ERRCODE = 'check_violation'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.chantiers WHERE id = v_chantier) THEN
    RAISE EXCEPTION 'projet inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  v_quete := CASE WHEN s.provenance = 'ctg' THEN nullif(s.proposition ->> 'ctg_quest_id', '')::uuid END;
  IF v_quete IS NOT NULL THEN
    SELECT ctg_quest_id INTO v_actuelle FROM public.chantiers WHERE id = v_chantier;
    IF v_actuelle IS NOT NULL AND v_actuelle <> v_quete THEN
      RAISE EXCEPTION 'ce projet a déjà une autre quête' USING ERRCODE = 'check_violation';
    END IF;
    IF EXISTS (SELECT 1 FROM public.chantiers WHERE ctg_quest_id = v_quete AND id <> v_chantier) THEN
      RAISE EXCEPTION 'cette quête est déjà reliée à un projet' USING ERRCODE = 'check_violation';
    END IF;
    UPDATE public.chantiers SET ctg_quest_id = v_quete, maj_le = now() WHERE id = v_chantier;
  END IF;
  v_mission := (SELECT id FROM public.projets WHERE id = nullif(s.proposition ->> 'projet_id', '')::uuid);
  IF v_mission IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.chantiers WHERE projet_id = v_mission) THEN
    UPDATE public.chantiers SET projet_id = v_mission, maj_le = now() WHERE id = v_chantier AND projet_id IS NULL;
  END IF;
  PERFORM public.traiter_signal(p_signal, v_chantier, p_acteur);
END;
$$;

REVOKE ALL ON FUNCTION public.proposer_champ(text, text, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mes_propositions(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.proposant_partie_prenante() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.proposer_champ(text, text, text, text, uuid), public.mes_propositions(uuid) TO authenticated, service_role;
