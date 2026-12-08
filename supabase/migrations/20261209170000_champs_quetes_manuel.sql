-- Champs, suite (demande de PA du 8/12) :
--  1. Les quêtes créées directement dans la guilde Trois-Tiers sur ChangeTheGame remontent dans la salle d'attente des
--     Champs, comme les missions du Pilote, et la coordination les valide : en faire un projet (relié à la quête),
--     les rattacher à un projet existant (qui prend la quête s'il n'en a pas), ou les écarter. Rien n'est adopté sans
--     décision. Le site lit les quêtes avec le jeton CTG d'un·e admin de la guilde ; la base ne garde que l'identifiant.
--  2. La coordination peut créer un projet à la main sur troistiers.space (sans champ d'origine). Il pourra devenir une
--     quête plus tard, à l'activation, si son référent le souhaite.

-- Quêtes de la guilde reçues du site : [{id, titre, description, url, nature, statut, brouillon}]. Une quête déjà reliée
-- (projet de la base ou chantier) ou déjà reçue n'entre pas. Coordination. Renvoie le nombre de nouveaux champs.
CREATE FUNCTION public.capter_quetes_ctg(p_quetes jsonb, p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v int;
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  WITH q AS (
    SELECT DISTINCT ON (x ->> 'id') (x ->> 'id')::uuid AS id, x
    FROM jsonb_array_elements(COALESCE(p_quetes, '[]'::jsonb)) x
    WHERE (x ->> 'id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  ), nouvelles AS (
    INSERT INTO public.signaux (source, titre, contenu, lien, provenance, origine_id, proposition)
    SELECT 'ctg', left(COALESCE(nullif(trim(q.x ->> 'titre'), ''), 'Quête sans titre'), 300),
           nullif(left(q.x ->> 'description', 4000), ''),
           CASE WHEN q.x ->> 'url' ~ '^https://' THEN q.x ->> 'url' END,
           'ctg', q.id::text,
           jsonb_build_object('ctg_quest_id', q.id, 'nature', q.x ->> 'nature', 'statut', q.x ->> 'statut',
                              'brouillon', COALESCE((q.x ->> 'brouillon')::boolean, false), 'niveau', 'parties_prenantes')
    FROM q
    WHERE NOT EXISTS (SELECT 1 FROM public.chantiers c WHERE c.ctg_quest_id = q.id)
      AND NOT EXISTS (SELECT 1 FROM public.chantier_alias a JOIN public.chantiers c ON c.id = a.chantier_id
                      WHERE a.provenance = 'ctg' AND a.origine_id = q.id::text)
      AND NOT EXISTS (SELECT 1 FROM public.projets p WHERE p.ctg_quete_id = q.id)
    ON CONFLICT (provenance, origine_id) DO NOTHING
    RETURNING 1)
  SELECT count(*) INTO v FROM nouvelles;
  RETURN v;
END;
$$;

-- « En faire un projet » : comme avant, et un champ venu de ChangeTheGame donne un projet déjà relié à sa quête.
CREATE OR REPLACE FUNCTION public.qualifier_champ(p_signal uuid, p_titre text DEFAULT NULL, p_type text DEFAULT NULL,
                                                  p_niveau text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        s public.signaux;
        v_projet uuid;
        v_quete uuid;
        v_id uuid;
BEGIN
  SELECT * INTO s FROM public.signaux WHERE id = p_signal FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'champ inconnu' USING ERRCODE = 'no_data_found'; END IF;
  IF s.statut <> 'en_attente' THEN RAISE EXCEPTION 'champ déjà traité' USING ERRCODE = 'check_violation'; END IF;
  v_projet := (SELECT id FROM public.projets WHERE id = nullif(s.proposition ->> 'projet_id', '')::uuid);
  v_quete := CASE WHEN s.provenance = 'ctg' THEN nullif(s.proposition ->> 'ctg_quest_id', '')::uuid END;
  IF v_quete IS NOT NULL AND EXISTS (SELECT 1 FROM public.chantiers WHERE ctg_quest_id = v_quete) THEN
    RAISE EXCEPTION 'cette quête est déjà reliée à un projet' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.chantiers (titre, type, type_confirme, statut, niveau_affichage, synthese, provenance, origine_id,
                                projet_id, ctg_quest_id, qualifie_par, qualifie_le, cree_par)
  VALUES (left(COALESCE(nullif(trim(p_titre), ''), nullif(trim(s.titre), ''), 'Champ sans titre'), 200),
          COALESCE(p_type, s.proposition ->> 'type'), COALESCE(p_type, s.proposition ->> 'type') IS NOT NULL, 'qualifie',
          COALESCE(p_niveau, s.proposition ->> 'niveau', 'parties_prenantes'), s.contenu,
          CASE WHEN s.provenance IN ('pilote', 'ctg') THEN s.provenance ELSE 'signal' END,
          COALESCE(s.origine_id, s.id::text), v_projet, v_quete, v_acteur, now(), v_acteur)
  RETURNING id INTO v_id;
  PERFORM public.traiter_signal(p_signal, v_id, p_acteur);
  PERFORM public.noter(v_acteur, 'humain', 'champ_qualifie', 'chantier', v_id::text, NULL,
                       jsonb_build_object('signal', p_signal, 'type', p_type, 'niveau', p_niveau, 'quete', v_quete));
  RETURN v_id;
END;
$$;

-- « Rattacher » un champ à un projet existant. Un champ venu de ChangeTheGame relie aussi sa quête au projet, si le
-- projet n'en a pas encore (sinon refus : un projet, une quête).
CREATE FUNCTION public.rattacher_champ(p_signal uuid, p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_chantier uuid := public.chantier_actuel(p_chantier);
        s public.signaux;
        v_quete uuid;
        v_actuelle uuid;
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
  PERFORM public.traiter_signal(p_signal, v_chantier, p_acteur);
END;
$$;

-- Créer un projet à la main sur troistiers.space (coordination) : qualifié d'emblée, au niveau d'affichage choisi.
CREATE FUNCTION public.creer_projet_manuel(p_titre text, p_type text, p_niveau text, p_synthese text DEFAULT NULL,
                                           p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_id uuid;
BEGIN
  IF nullif(trim(p_titre), '') IS NULL THEN RAISE EXCEPTION 'titre manquant' USING ERRCODE = 'check_violation'; END IF;
  INSERT INTO public.chantiers (titre, type, type_confirme, statut, niveau_affichage, synthese, provenance,
                                qualifie_par, qualifie_le, cree_par)
  VALUES (left(trim(p_titre), 200), p_type, p_type IS NOT NULL, 'qualifie', COALESCE(p_niveau, 'parties_prenantes'),
          nullif(trim(p_synthese), ''), 'manuel', v_acteur, now(), v_acteur)
  RETURNING id INTO v_id;
  PERFORM public.noter(v_acteur, 'humain', 'projet_cree_a_la_main', 'chantier', v_id::text, NULL,
                       jsonb_build_object('titre', p_titre, 'type', p_type, 'niveau', p_niveau));
  RETURN v_id;
END;
$$;

-- Compteur : les quêtes ne sont comptées qu'une fois captées (le site les lit à l'ouverture de la salle).
REVOKE ALL ON FUNCTION public.capter_quetes_ctg(jsonb, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.rattacher_champ(uuid, uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.creer_projet_manuel(text, text, text, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.capter_quetes_ctg(jsonb, uuid), public.rattacher_champ(uuid, uuid, uuid),
  public.creer_projet_manuel(text, text, text, text, uuid) TO authenticated, service_role;
