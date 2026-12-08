-- Une seule liste de projets (décision de PA du 8/12, option A, avec « Coordination / socle » en plus).
--
-- 1. Le type du projet (celui de la salle d'attente) devient la seule « nature » : Groupe de travail, Mission interne,
--    Mission avec accompagnant·es, Coordination / socle (le fonctionnement de Trois-Tiers), Piste, Opportunité. La nature de la quête ChangeTheGame s'en déduit (nature_depuis_type).
-- 2. Chaque projet qualifié a sa fiche : un champ qualifié sans fiche (projet créé à la main, quête née sur CTG,
--    proposition d'un membre) en reçoit une ; chaque ancien projet du site (hors missions du Pilote, qui passent par la
--    salle d'attente) reçoit son chantier, avec un type proposé (à confirmer par la coordination).
-- 3. L'équipe du projet (référent, parties prenantes : chantier_membres) donne l'accès à la fiche : chaque membre reçoit
--    le badge de projet correspondant (référent → referent_mission, partie prenante → membre_equipe), retiré quand il
--    quitte l'équipe. Les équipes existantes (badges de projet) sont recopiées une fois. La coordination garde toujours la
--    main (niveau 5) : personne ne peut la retirer.
-- 4. projets_membre : la liste de la page Projets (projets qualifiés seulement), avec le type, le rôle de la personne et,
--    pour la coordination, une vue « membre » (par défaut) ou « coordination » (tout).

-- 1. Types
CREATE FUNCTION public.types_projet()
RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT ARRAY['gt', 'mission_interne', 'mission_accompagnants', 'socle', 'piste', 'opportunite'];
$$;
ALTER TABLE public.chantiers DROP CONSTRAINT IF EXISTS chantiers_type_check;
ALTER TABLE public.chantiers ADD CONSTRAINT chantiers_type_check
  CHECK (type IN ('gt', 'mission_interne', 'mission_accompagnants', 'socle', 'piste', 'opportunite'));

CREATE OR REPLACE FUNCTION public.type_depuis_famille(p_famille text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN p_famille IS NULL THEN NULL
    WHEN p_famille = 'gt-pistes' THEN 'piste'
    WHEN p_famille LIKE 'gt-%' THEN 'gt'
    WHEN p_famille LIKE 'socle-%' THEN 'socle'
    WHEN p_famille LIKE 'coordination-%' THEN 'mission_accompagnants'
  END;
$$;

CREATE FUNCTION public.nature_depuis_type(p_type text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_type
    WHEN 'gt' THEN 'groupe_travail' WHEN 'piste' THEN 'idee' WHEN 'opportunite' THEN 'opportunite'
    WHEN 'mission_interne' THEN 'mission' WHEN 'mission_accompagnants' THEN 'mission'
    WHEN 'socle' THEN 'mission'
    ELSE 'projet' END;
$$;

-- Type proposé pour un ancien projet : sa famille du Pilote d'abord, sinon sa nature.
CREATE FUNCTION public.type_propose(p public.projets)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(
    CASE WHEN p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL
         THEN public.type_depuis_famille(public.famille_mission(p.source_pilote, p)) END,
    CASE p.nature WHEN 'groupe_travail' THEN 'gt' WHEN 'idee' THEN 'piste' WHEN 'opportunite' THEN 'opportunite'
                  WHEN 'mission' THEN 'mission_accompagnants' ELSE 'mission_interne' END);
$$;

CREATE FUNCTION public.niveau_depuis_sensibilite(p_sensibilite text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_sensibilite WHEN 'transparent' THEN 'public' WHEN 'semi_sensible' THEN 'membres' ELSE 'parties_prenantes' END;
$$;
CREATE FUNCTION public.sensibilite_depuis_niveau(p_niveau text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_niveau WHEN 'public' THEN 'transparent' WHEN 'membres' THEN 'semi_sensible' ELSE 'sensible' END;
$$;

-- Les champs encore en salle d'attente prennent le nouveau type « Coordination / socle ».
UPDATE public.signaux SET proposition = jsonb_set(proposition, '{type}', to_jsonb(public.type_depuis_famille(proposition ->> 'famille')))
WHERE statut = 'en_attente' AND provenance = 'pilote' AND public.type_depuis_famille(proposition ->> 'famille') IS NOT NULL;
-- Les projets déjà qualifiés depuis une mission du Pilote aussi, s'ils gardaient le type proposé d'office.
UPDATE public.chantiers c SET type = public.type_depuis_famille(public.famille_mission(p.source_pilote, p))
FROM public.projets p
WHERE c.projet_id = p.id AND c.provenance = 'pilote' AND p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL
  AND c.type = 'mission_interne'
  AND public.type_depuis_famille(public.famille_mission(p.source_pilote, p)) = 'socle';

CREATE OR REPLACE FUNCTION public.proposer_champ(p_titre text, p_type text, p_contenu text DEFAULT NULL, p_territoire text DEFAULT NULL,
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
  IF p_type IS NOT NULL AND p_type NOT IN (SELECT unnest(public.types_projet())) THEN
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

-- Les fiches créées d'office pour un projet qualifié (marque, pour pouvoir les remplacer par une mission fusionnée).
ALTER TABLE public.projets ADD COLUMN cree_depuis_chantier boolean NOT NULL DEFAULT false;

-- 3. Équipe du projet → badges de projet (accès à la fiche)
CREATE FUNCTION public.equiper_membre_projet(p_projet uuid, p_personne uuid, p_role text, p_par uuid)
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

CREATE FUNCTION public.equipe_vers_badges()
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

-- 2. Un champ qualifié sans fiche en reçoit une ; l'équipe déjà désignée reçoit ses badges.
CREATE FUNCTION public.chantier_vers_projet()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_projet uuid; m record;
BEGIN
  IF NEW.statut NOT IN ('qualifie', 'en_sommeil') OR NEW.projet_id IS NOT NULL THEN RETURN NULL; END IF;
  INSERT INTO public.projets (nature, titre, sensibilite, provenance, cree_par, ctg_quete_id, cree_depuis_chantier)
  VALUES (public.nature_depuis_type(NEW.type), NEW.titre, public.sensibilite_depuis_niveau(NEW.niveau_affichage),
          CASE WHEN NEW.provenance = 'ctg' THEN 'ctg' ELSE 'site' END, COALESCE(NEW.qualifie_par, NEW.cree_par),
          CASE WHEN NEW.ctg_quest_id IS NOT NULL
                    AND NOT EXISTS (SELECT 1 FROM public.projets WHERE ctg_quete_id = NEW.ctg_quest_id) THEN NEW.ctg_quest_id END,
          true)
  RETURNING id INTO v_projet;
  UPDATE public.chantiers SET projet_id = v_projet WHERE id = NEW.id;
  FOR m IN SELECT personne_id, role, ajoute_par FROM public.chantier_membres WHERE chantier_id = NEW.id LOOP
    PERFORM public.equiper_membre_projet(v_projet, m.personne_id, m.role, m.ajoute_par);
  END LOOP;
  RETURN NULL;
END;
$$;

-- Reprise : chaque ancien projet (hors missions du Pilote) reçoit son chantier, qualifié, au type proposé.
INSERT INTO public.chantiers (titre, type, type_confirme, statut, niveau_affichage, provenance, origine_id, projet_id,
                              ctg_quest_id, qualifie_le, cree_par)
SELECT left(p.titre, 200), public.type_propose(p), false, 'qualifie', public.niveau_depuis_sensibilite(p.sensibilite),
       'base', p.id::text, p.id,
       CASE WHEN p.ctg_quete_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.chantiers c2 WHERE c2.ctg_quest_id = p.ctg_quete_id)
            THEN p.ctg_quete_id END,
       now(), p.cree_par
FROM public.projets p
WHERE NOT (p.source_pilote IS NOT NULL AND p.parent_id IS NOT NULL)
  AND NOT EXISTS (SELECT 1 FROM public.chantiers c WHERE c.projet_id = p.id)
ON CONFLICT (provenance, origine_id) DO NOTHING;

-- Reprise : les équipes existantes (badges de projet actifs) deviennent référent et parties prenantes.
INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_le)
SELECT DISTINCT ON (c.id, ba.personne_id) c.id, ba.personne_id, 'partie_prenante', ba.debut
FROM public.chantiers c
JOIN public.badge_attributions ba ON ba.portee_type = 'projet' AND ba.portee_id = c.projet_id
WHERE ba.statut = 'actif' AND (ba.fin IS NULL OR ba.fin > now())
  AND ba.badge_code IN ('referent_mission', 'membre_equipe', 'animateur_gt')
  AND c.statut NOT IN ('ecarte')
ON CONFLICT (chantier_id, personne_id) DO NOTHING;
UPDATE public.chantier_membres m SET role = 'referent'
FROM (SELECT DISTINCT ON (c.id) c.id AS chantier_id, ba.personne_id
      FROM public.chantiers c
      JOIN public.badge_attributions ba ON ba.portee_type = 'projet' AND ba.portee_id = c.projet_id
      WHERE ba.statut = 'actif' AND (ba.fin IS NULL OR ba.fin > now())
        AND ba.badge_code IN ('referent_mission', 'animateur_gt')
        AND NOT EXISTS (SELECT 1 FROM public.chantier_membres r WHERE r.chantier_id = c.id AND r.role = 'referent')
      ORDER BY c.id, ba.debut) r
WHERE m.chantier_id = r.chantier_id AND m.personne_id = r.personne_id;

CREATE TRIGGER chantier_membres_badges AFTER INSERT OR UPDATE OF role OR DELETE ON public.chantier_membres
  FOR EACH ROW EXECUTE FUNCTION public.equipe_vers_badges();
CREATE TRIGGER chantiers_fiche AFTER INSERT OR UPDATE OF statut ON public.chantiers
  FOR EACH ROW EXECUTE FUNCTION public.chantier_vers_projet();
-- Les champs déjà qualifiés sans fiche en reçoivent une maintenant.
UPDATE public.chantiers SET statut = statut WHERE statut IN ('qualifie', 'en_sommeil') AND projet_id IS NULL;
-- Les équipes reprises ou déjà désignées reçoivent leurs badges.
SELECT public.equiper_membre_projet(c.projet_id, m.personne_id, m.role, m.ajoute_par)
FROM public.chantier_membres m JOIN public.chantiers c ON c.id = m.chantier_id WHERE c.projet_id IS NOT NULL;

-- Fusion d'un champ dans un projet : une mission du Pilote remplace la fiche vide créée d'office.
CREATE OR REPLACE FUNCTION public.rattacher_champ(p_signal uuid, p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_chantier uuid := public.chantier_actuel(p_chantier);
        s public.signaux;
        v_quete uuid;
        v_actuelle uuid;
        v_mission uuid;
        v_vide uuid;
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
    -- La fiche créée d'office pour le projet (encore vide : aucune tâche) cède la place à la mission.
    SELECT projet_id INTO v_vide FROM public.chantiers WHERE id = v_chantier;
    IF v_vide IS NOT NULL AND NOT (EXISTS (SELECT 1 FROM public.projets WHERE id = v_vide AND cree_depuis_chantier)
                                   AND NOT EXISTS (SELECT 1 FROM public.taches WHERE projet_id = v_vide)) THEN
      v_vide := NULL;
      v_mission := NULL;   -- le projet a déjà une vraie fiche : la mission reste à part (relevée dans le journal)
    END IF;
    IF v_mission IS NOT NULL THEN
      UPDATE public.chantiers SET projet_id = v_mission, maj_le = now() WHERE id = v_chantier;
      IF v_vide IS NOT NULL THEN
        UPDATE public.badge_attributions SET statut = 'expire', fin = now()
        WHERE portee_type = 'projet' AND portee_id = v_vide AND statut IN ('actif', 'propose');
        DELETE FROM public.projets WHERE id = v_vide;
      END IF;
      PERFORM public.equiper_membre_projet(v_mission, m.personne_id, m.role, m.ajoute_par)
      FROM public.chantier_membres m WHERE m.chantier_id = v_chantier;
    END IF;
  END IF;
  PERFORM public.traiter_signal(p_signal, v_chantier, p_acteur);
END;
$$;

-- Le chantier d'un projet (le plus récent s'il y en a plusieurs).
CREATE FUNCTION public.chantier_du_projet(p_projet uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT id FROM public.chantiers WHERE projet_id = p_projet AND statut <> 'ecarte' ORDER BY cree_le DESC LIMIT 1;
$$;

-- L'équipe d'un projet, pour sa fiche : visible des membres de l'équipe et de qui voit le projet au niveau N3 ;
-- gérable par le référent (parties prenantes) et la coordination (tout).
CREATE FUNCTION public.equipe_projet(p_projet uuid, p_acteur uuid DEFAULT NULL)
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

-- Le type d'un projet (coordination) : la nature de la quête suit, sauf pour une copie du Pilote (lecture seule).
CREATE FUNCTION public.regler_type_projet(p_projet uuid, p_type text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_chantier uuid := public.chantier_du_projet(p_projet);
        p public.projets;
BEGIN
  IF p_type IS NULL OR NOT (p_type = ANY (public.types_projet())) THEN
    RAISE EXCEPTION 'type inconnu' USING ERRCODE = 'check_violation';
  END IF;
  SELECT * INTO p FROM public.projets WHERE id = p_projet;
  IF NOT FOUND THEN RAISE EXCEPTION 'projet introuvable' USING ERRCODE = 'no_data_found'; END IF;
  IF v_chantier IS NULL THEN
    INSERT INTO public.chantiers (titre, type, type_confirme, statut, niveau_affichage, provenance, origine_id, projet_id,
                                  qualifie_par, qualifie_le, cree_par)
    VALUES (left(p.titre, 200), p_type, true, 'qualifie', public.niveau_depuis_sensibilite(p.sensibilite), 'base', p.id::text,
            p.id, v_acteur, now(), v_acteur)
    ON CONFLICT (provenance, origine_id) DO UPDATE SET type = EXCLUDED.type, type_confirme = true, statut = 'qualifie';
  ELSE
    UPDATE public.chantiers SET type = p_type, type_confirme = true, maj_le = now() WHERE id = v_chantier;
  END IF;
  IF NOT p.synchro_externe AND p.nature IS DISTINCT FROM public.nature_depuis_type(p_type) THEN
    UPDATE public.projets SET nature = public.nature_depuis_type(p_type) WHERE id = p_projet;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'type_projet', 'projet', p_projet::text, NULL, jsonb_build_object('type', p_type));
END;
$$;

-- Gérer l'équipe depuis la fiche d'un projet (designer_chantier fait les vérifications de droits).
CREATE FUNCTION public.designer_equipe_projet(p_projet uuid, p_personne uuid, p_role text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_chantier uuid := public.chantier_du_projet(p_projet);
BEGIN
  IF v_chantier IS NULL THEN RAISE EXCEPTION 'ce projet n''a pas encore d''équipe (pas qualifié)' USING ERRCODE = 'check_violation'; END IF;
  IF p_role IS NOT NULL AND p_role NOT IN ('referent', 'partie_prenante', 'vacant') THEN
    RAISE EXCEPTION 'rôle inconnu' USING ERRCODE = 'check_violation';
  END IF;
  IF p_role IS DISTINCT FROM 'vacant' AND NOT EXISTS (SELECT 1 FROM public.personnes WHERE id = p_personne) THEN
    RAISE EXCEPTION 'personne inconnue' USING ERRCODE = 'no_data_found';
  END IF;
  PERFORM public.designer_chantier(v_chantier, p_personne, p_role, p_acteur);
END;
$$;

-- 4. La liste de la page Projets.
CREATE FUNCTION public.projets_membre(p_acteur uuid DEFAULT NULL, p_vue_coordination boolean DEFAULT false)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH moi AS (SELECT public.acteur(p_acteur) AS id),
  base AS (
    SELECT p, c, m.role,
           CASE WHEN public.niveau_reseau(moi.id) >= 5 AND NOT p_vue_coordination
                THEN CASE WHEN m.role IS NOT NULL OR public.niveau_projet(moi.id, p.id) >= 4 AND EXISTS (
                            SELECT 1 FROM public.badge_attributions ba WHERE ba.personne_id = moi.id AND ba.portee_type = 'projet'
                              AND ba.portee_id = p.id AND ba.statut = 'actif' AND (ba.fin IS NULL OR ba.fin > now()))
                          THEN 4 ELSE LEAST(public.niveau_reseau(moi.id), 3) END
                ELSE public.niveau_projet(moi.id, p.id) END AS niveau
    FROM public.projets p
    CROSS JOIN moi
    LEFT JOIN LATERAL (SELECT * FROM public.chantiers c WHERE c.projet_id = p.id AND c.statut <> 'ecarte'
                       ORDER BY c.cree_le DESC LIMIT 1) c ON true
    LEFT JOIN public.chantier_membres m ON m.chantier_id = c.id AND m.personne_id = moi.id
    WHERE public.mission_qualifiee(p)
  )
  SELECT COALESCE(jsonb_agg(v ORDER BY v ->> 'titre'), '[]'::jsonb)
  FROM (SELECT public.vue_projet((b.p).id, b.niveau)
               || jsonb_build_object('type', COALESCE((b.c).type, public.type_propose(b.p)),
                                     'type_confirme', COALESCE((b.c).type_confirme, false),
                                     'role', b.role, 'chantier', (b.c).id,
                                     'classe', (SELECT jsonb_build_object('code', cq.code, 'libelle', cq.libelle, 'ordre', cq.ordre)
                                                FROM public.classes_quete cq WHERE cq.code = public.classe_projet(b.p))) v
        FROM base b) s
  WHERE v ->> 'id' IS NOT NULL;
$$;

REVOKE ALL ON FUNCTION public.equiper_membre_projet(uuid, uuid, text, uuid), public.equipe_vers_badges(),
  public.chantier_vers_projet(), public.type_propose(public.projets), public.chantier_du_projet(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.equipe_projet(uuid, uuid), public.regler_type_projet(uuid, text, uuid),
  public.designer_equipe_projet(uuid, uuid, text, uuid), public.projets_membre(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.equipe_projet(uuid, uuid), public.regler_type_projet(uuid, text, uuid),
  public.designer_equipe_projet(uuid, uuid, text, uuid), public.projets_membre(uuid, boolean) TO authenticated, service_role;
