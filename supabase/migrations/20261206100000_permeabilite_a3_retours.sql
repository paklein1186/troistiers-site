-- Perméabilité Pilote ↔ base ↔ ChangeTheGame, étape 3 : les retours (décision de PA du 4/12).
-- Toutes les 15 minutes, le serveur du site lit ce qui a bougé sur les quêtes reliées (guild-quest-sync, action
-- « changes ») et le passe ici, avant d'envoyer quoi que ce soit (étape 2) :
--   - tâches prises ou cochées sur ChangeTheGame : dernier état gardé dans taches_ctg ; pour une tâche tenue par le site,
--     reprise dans la tâche ; pour une copie du Pilote (lecture seule), retour en file dans le journal du Pilote
--     (provenance « ctg ») ; tant que la base n'a pas changé le statut elle-même, c'est cet état qui repart vers CTG ;
--   - heures déclarées : heures_taches (provenance « ctg », une déclaration n'arrive qu'une fois) ;
--   - décisions, nouvelles, messages et réponses : evenements_ctg, avec leur niveau de lecture (résumé de l'étape 4).
-- Retour en arrière : supabase/rollbacks/20261206100000_permeabilite_a3_retours.sql

-- Dernier état de chaque tâche vu sur ChangeTheGame.
CREATE TABLE public.taches_ctg (
  tache_id uuid PRIMARY KEY REFERENCES public.taches(id) ON DELETE CASCADE,
  statut text NOT NULL CHECK (statut IN ('a_faire', 'en_cours', 'fait', 'bloque')),
  statut_base text NOT NULL,              -- statut de la base au moment où l'état de CTG a été lu
  assignes uuid[] NOT NULL DEFAULT '{}',  -- personnes assignées sur CTG (connues de la base)
  cochee_par uuid REFERENCES public.personnes(id) ON DELETE SET NULL,
  vu_le timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.taches_ctg ENABLE ROW LEVEL SECURITY;

-- Ce qui se passe sur la quête, pour le résumé hebdomadaire (étape 4). Gardé 92 jours.
CREATE TABLE public.evenements_ctg (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  projet_id uuid NOT NULL REFERENCES public.projets(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('decision', 'nouvelle', 'message', 'reponse', 'tache', 'heures')),
  ref_ctg text NOT NULL,
  niveau text NOT NULL CHECK (niveau IN ('suivi', 'contributeur', 'equipe', 'lead')),
  titre text CHECK (length(titre) <= 600),
  auteur uuid,                            -- profil CTG (= personnes.id quand la personne est connue de la base)
  auteur_nom text CHECK (length(auteur_nom) <= 200),
  details jsonb,
  quand timestamptz NOT NULL,
  recu_le timestamptz NOT NULL DEFAULT now(),
  UNIQUE (type, ref_ctg)
);
CREATE INDEX evenements_ctg_projet ON public.evenements_ctg (projet_id, quand DESC);
ALTER TABLE public.evenements_ctg ENABLE ROW LEVEL SECURITY;

-- Curseurs de lecture (« depuis quand ai-je lu ? »).
CREATE TABLE public.curseurs_ctg (nom text PRIMARY KEY, depuis timestamptz NOT NULL);
ALTER TABLE public.curseurs_ctg ENABLE ROW LEVEL SECURITY;

-- Le journal des retours du Pilote dit d'où vient chaque retour (contrat : site, ctg…).
ALTER TABLE public.pilote_retours ADD COLUMN provenance text NOT NULL DEFAULT 'site' CHECK (provenance IN ('site', 'ctg'));
ALTER TABLE public.pilote_retours ADD COLUMN ref_ctg text;

CREATE FUNCTION public.curseur_ctg(p_nom text)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT depuis FROM curseurs_ctg WHERE nom = p_nom;
$$;

CREATE FUNCTION public.noter_curseur_ctg(p_nom text, p_depuis timestamptz)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  INSERT INTO curseurs_ctg (nom, depuis) VALUES (p_nom, p_depuis)
  ON CONFLICT (nom) DO UPDATE SET depuis = GREATEST(curseurs_ctg.depuis, EXCLUDED.depuis);
$$;

-- Reprendre ce qui a bougé sur la quête d'un projet. p : un élément de « quetes » de la réponse de CTG.
CREATE FUNCTION public.integrer_retours_ctg(p_projet uuid, p_quete uuid, p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pr public.projets;
  x jsonb;
  t public.taches;
  tc public.taches_ctg;
  v_statut text;
  v_assignes uuid[];
  v_nouveaux uuid[];
  v_par uuid;
  v_copie boolean;
  v_tache uuid;
  v_personne uuid;
  n_taches int := 0; n_nees int := 0; n_heures int := 0; n_sans int := 0; n_evts int := 0;
  k text;
BEGIN
  IF NOT (auth.uid() IS NULL AND public.appel_serveur()) THEN
    RAISE EXCEPTION 'réservé au serveur du site' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT * INTO pr FROM projets WHERE id = p_projet AND ctg_quete_id = p_quete;
  IF NOT FOUND THEN RAISE EXCEPTION 'quête non reliée à ce projet' USING ERRCODE = 'check_violation'; END IF;
  v_copie := pr.synchro_externe AND pr.source_pilote IS NOT NULL;

  -- Tâches.
  FOR x IN SELECT * FROM jsonb_array_elements(COALESCE(p -> 'taches', '[]')) LOOP
    t := NULL;
    IF (x ->> 'id') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
      SELECT * INTO t FROM taches WHERE id = (x ->> 'id')::uuid AND projet_id = p_projet AND NOT absence;
    END IF;
    IF t.id IS NULL THEN n_nees := n_nees + 1; CONTINUE; END IF;   -- née sur CTG : la base ne l'adopte pas d'elle-même
    v_statut := CASE upper(x ->> 'statut') WHEN 'DONE' THEN 'fait' WHEN 'IN_PROGRESS' THEN 'en_cours' ELSE 'a_faire' END;
    IF v_statut = 'a_faire' AND t.statut = 'bloque' THEN v_statut := 'bloque'; END IF;   -- CTG ne connaît pas « bloqué »
    SELECT COALESCE(array_agg(DISTINCT pe.id), '{}') INTO v_assignes
    FROM jsonb_array_elements(COALESCE(x -> 'assignes', '[]')) a
    JOIN personnes pe ON pe.id::text = a ->> 'profil_id';
    SELECT pe.id INTO v_par FROM personnes pe WHERE pe.id::text = x -> 'cochee_par' ->> 'profil_id';
    SELECT * INTO tc FROM taches_ctg WHERE tache_id = t.id;
    v_nouveaux := ARRAY(SELECT u FROM unnest(v_assignes) u
                        WHERE u <> ALL (COALESCE(tc.assignes, '{}')) AND u <> ALL (array_remove(array_append(t.responsables, t.responsable), NULL)));
    IF NOT v_copie THEN
      -- Tâche tenue par le site : reprise directe (statut, personnes qui l'ont prise).
      UPDATE taches SET statut = v_statut,
        responsables = ARRAY(SELECT DISTINCT u FROM unnest(t.responsables || v_nouveaux) u),
        maj_le = now()
      WHERE id = t.id AND (statut IS DISTINCT FROM v_statut OR cardinality(v_nouveaux) > 0);
    ELSE
      -- Copie du Pilote : retour en file, que l'artefact reprendra (journal des retours).
      IF v_statut IS DISTINCT FROM t.statut AND v_statut IS DISTINCT FROM tc.statut THEN
        DELETE FROM pilote_retours WHERE integre_le IS NULL AND transmis_le IS NULL AND action = 'statut_tache'
          AND tache_id = t.id AND provenance = 'ctg';
        INSERT INTO pilote_retours (source, projet_id, tache_id, tache_ref, action, valeur, auteur, provenance, ref_ctg)
        VALUES (pr.source_pilote, p_projet, t.id, t.ref_externe, 'statut_tache', jsonb_build_object('statut', v_statut),
                v_par, 'ctg', x ->> 'subtask_id');
      END IF;
      IF cardinality(v_nouveaux) > 0 THEN
        INSERT INTO pilote_retours (source, projet_id, tache_id, tache_ref, action, texte, auteur, provenance, ref_ctg)
        SELECT pr.source_pilote, p_projet, t.id, t.ref_externe, 'commentaire',
               'Prise sur ChangeTheGame par ' || COALESCE(pe.nom, 'une personne de la guilde') || '.', pe.id, 'ctg', x ->> 'subtask_id'
        FROM unnest(v_nouveaux) u JOIN personnes pe ON pe.id = u;
      END IF;
    END IF;
    INSERT INTO taches_ctg (tache_id, statut, statut_base, assignes, cochee_par, vu_le)
    VALUES (t.id, v_statut, CASE WHEN v_copie THEN t.statut ELSE v_statut END, v_assignes, v_par, now())
    ON CONFLICT (tache_id) DO UPDATE SET statut = EXCLUDED.statut, statut_base = EXCLUDED.statut_base,
      assignes = EXCLUDED.assignes, cochee_par = EXCLUDED.cochee_par, vu_le = EXCLUDED.vu_le;
    INSERT INTO evenements_ctg (projet_id, type, ref_ctg, niveau, titre, auteur, auteur_nom, details, quand)
    VALUES (p_projet, 'tache', (x ->> 'subtask_id') || ':' || COALESCE(x ->> 'maj_le', ''),
            CASE WHEN t.visibilite = 'ouverte' THEN 'suivi' ELSE 'equipe' END, left(t.titre, 600),
            CASE WHEN (x -> 'cochee_par' ->> 'profil_id') ~ '^[0-9a-f-]{36}$' THEN (x -> 'cochee_par' ->> 'profil_id')::uuid END,
            left(x -> 'cochee_par' ->> 'nom', 200),
            jsonb_build_object('statut', v_statut, 'assignes', to_jsonb(v_assignes)), COALESCE((x ->> 'maj_le')::timestamptz, now()))
    ON CONFLICT (type, ref_ctg) DO NOTHING;
    n_taches := n_taches + 1;
  END LOOP;

  -- Heures (seulement sur une tâche de la base ; une heure « sur la quête » n'a pas de tâche où se ranger).
  FOR x IN SELECT * FROM jsonb_array_elements(COALESCE(p -> 'heures', '[]')) LOOP
    v_tache := NULL;
    IF (x ->> 'tache') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
      SELECT id INTO v_tache FROM taches WHERE id = (x ->> 'tache')::uuid AND projet_id = p_projet;
    END IF;
    IF v_tache IS NULL OR NOT ((x ->> 'heures') ~ '^[0-9]+(\.[0-9]+)?$') OR (x ->> 'heures')::numeric NOT BETWEEN 0.01 AND 200
       OR lower(COALESCE(x ->> 'statut', '')) IN ('rejected', 'refused', 'rejete', 'refuse') THEN
      n_sans := n_sans + 1; CONTINUE;
    END IF;
    SELECT pe.id INTO v_personne FROM personnes pe WHERE pe.id::text = x -> 'personne' ->> 'profil_id';
    PERFORM public.declarer_heures(v_tache, round((x ->> 'heures')::numeric, 2), (x ->> 'declare_le')::date,
                                   left(x ->> 'titre', 500), v_personne, 'ctg', x ->> 'id', NULL);
    n_heures := n_heures + 1;
  END LOOP;

  -- Décisions, nouvelles, messages, réponses : pour le résumé (filtré par niveau à l'affichage).
  FOR k IN SELECT unnest(ARRAY['decisions', 'nouvelles', 'messages', 'reponses']) LOOP
    FOR x IN SELECT * FROM jsonb_array_elements(COALESCE(p -> k, '[]')) LOOP
      CONTINUE WHEN COALESCE(x ->> 'id', '') = '' OR COALESCE(x ->> 'niveau', '') NOT IN ('suivi', 'contributeur', 'equipe', 'lead');
      INSERT INTO evenements_ctg (projet_id, type, ref_ctg, niveau, titre, auteur, auteur_nom, details, quand)
      VALUES (p_projet, rtrim(k, 's'), x ->> 'id', x ->> 'niveau',
              left(COALESCE(x ->> 'question', x ->> 'titre', x ->> 'extrait'), 600),
              CASE WHEN (x -> 'auteur' ->> 'profil_id') ~ '^[0-9a-f-]{36}$' THEN (x -> 'auteur' ->> 'profil_id')::uuid END,
              left(x -> 'auteur' ->> 'nom', 200),
              jsonb_strip_nulls(jsonb_build_object('statut', x ->> 'statut', 'resultat', left(x ->> 'resultat', 1000),
                                                   'cloture_le', x ->> 'cloture_le', 'message_id', x ->> 'message_id')),
              COALESCE((x ->> 'creee_le')::timestamptz, (x ->> 'publiee_le')::timestamptz, (x ->> 'ecrit_le')::timestamptz,
                       (x ->> 'ecrite_le')::timestamptz, now()))
      ON CONFLICT (type, ref_ctg) DO UPDATE SET titre = EXCLUDED.titre, niveau = EXCLUDED.niveau, details = EXCLUDED.details;
      n_evts := n_evts + 1;
    END LOOP;
  END LOOP;
  DELETE FROM evenements_ctg WHERE projet_id = p_projet AND quand < now() - interval '92 days';

  PERFORM public.noter(NULL, 'systeme', 'retours_ctg', 'projet', p_projet::text, NULL,
    jsonb_build_object('taches', n_taches, 'nees_sur_ctg', n_nees, 'heures', n_heures, 'ignorees', n_sans, 'evenements', n_evts));
  RETURN jsonb_build_object('taches', n_taches, 'nees_sur_ctg', n_nees, 'heures', n_heures, 'ignorees', n_sans, 'evenements', n_evts);
END;
$$;

-- L'envoi (étape 2) tient compte de l'état vu sur ChangeTheGame.
CREATE OR REPLACE FUNCTION public.contenu_ctg(p_projet uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH p AS (
    SELECT pr.* FROM projets pr
    WHERE pr.id = p_projet AND pr.ctg_lien_auto AND pr.ctg_quete_id IS NOT NULL AND public.visibilite_quete(pr) IS NOT NULL
  ),
  reg AS (
    SELECT r.personne_id, r.niveau, r.fin FROM p, LATERAL public.registre_projet(p.id) r WHERE r.provenance <> 'ctg'
  )
  SELECT jsonb_build_object(
    'projet', p.id, 'quete', p.ctg_quete_id,
    'classe', (SELECT c.code_ctg FROM classes_quete c WHERE c.code = public.classe_projet(p)),
    'taches', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
          'id', x.id, 'titre', x.titre, 'visibilite', x.visibilite,
          'statut', CASE COALESCE(x.statut_ctg, x.statut) WHEN 'en_cours' THEN 'IN_PROGRESS' WHEN 'fait' THEN 'DONE' ELSE 'TODO' END,
          'echeance', x.echeance, 'ordre', x.ordre, 'assignes', x.responsables) ORDER BY x.ordre)
      FROM (SELECT t.id, t.titre, t.visibilite, t.statut, t.echeance,
                   -- Dernier état vu sur ChangeTheGame : il compte tant que la base n'a pas changé le statut depuis.
                   CASE WHEN tc.statut_base = t.statut THEN tc.statut END AS statut_ctg,
                   (row_number() OVER (ORDER BY t.echeance NULLS LAST, t.cree_le, t.id))::int AS ordre,
                   COALESCE((SELECT jsonb_agg(DISTINCT u) FROM unnest(array_append(t.responsables, t.responsable) || COALESCE(tc.assignes, '{}')) u
                             WHERE u IS NOT NULL AND EXISTS (SELECT 1 FROM personnes pe WHERE pe.id = u)), '[]'::jsonb) AS responsables
            FROM taches t LEFT JOIN taches_ctg tc ON tc.tache_id = t.id
            WHERE t.projet_id = p.id AND NOT t.absence) x), '[]'::jsonb),
    'taches_retirees', COALESCE((SELECT jsonb_agg(u ORDER BY u) FROM unnest(p.ctg_taches_envoyees) u
                                 WHERE u NOT IN (SELECT t.id FROM taches t WHERE t.projet_id = p.id AND NOT t.absence)), '[]'::jsonb),
    'registre', COALESCE((SELECT jsonb_agg(jsonb_build_object('profil_id', reg.personne_id, 'niveau', reg.niveau, 'fin', reg.fin)
                                           ORDER BY reg.personne_id) FROM reg), '[]'::jsonb),
    'retires', COALESCE((SELECT jsonb_agg(u ORDER BY u) FROM unnest(p.ctg_registre_envoye) u
                         WHERE u NOT IN (SELECT personne_id FROM reg)), '[]'::jsonb),
    'empreinte', p.ctg_contenu_empreinte)
  FROM p;
$$;


-- Le journal des retours du Pilote porte la provenance de chaque retour.
CREATE OR REPLACE FUNCTION public.journal_retours_pilote(p_source text, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.exiger_coordination(p_acteur);
  v_racine uuid;
  v jsonb;
BEGIN
  SELECT id INTO v_racine FROM public.projets WHERE ref_externe = p_source;
  WITH alias AS (SELECT DISTINCT ON (personne_id) personne_id, alias FROM public.alias_personnes
                 WHERE source = p_source AND personne_id IS NOT NULL ORDER BY personne_id, alias),
  r AS (
    SELECT r.cree_le AS quand, jsonb_strip_nulls(jsonb_build_object(
      'id', 'site-r-' || r.id, 'maj_le', r.cree_le, 'maj_par', a.alias, 'provenance', r.provenance, 'action', r.action,
      'tache', r.tache_ref, 'mission', CASE WHEN r.action = 'proposition' THEN nullif(split_part(p.ref_externe, ':mission:', 2), '') END,
      'rang', r.sous_tache_rang,
      -- Identifiant de la sous-tâche dans l'artefact (contrat 1.1) ; absent pour une ancienne référence par rang.
      'sous_tache', CASE WHEN r.sous_tache_ref !~ '^st-[0-9]+$' THEN r.sous_tache_ref END,
      'valeur', CASE r.action
                  WHEN 'statut_tache' THEN to_jsonb(CASE r.valeur ->> 'statut' WHEN 'a_faire' THEN 'todo' WHEN 'en_cours' THEN 'doing'
                                                    WHEN 'fait' THEN 'done' ELSE 'block' END)
                  WHEN 'sous_tache' THEN r.valeur -> 'fait' END,
      'titre', r.titre, 'texte', r.texte, 'auteur', CASE WHEN a.alias IS NULL THEN pe.nom END)) AS o
    FROM public.pilote_retours r
    JOIN public.projets p ON p.id = r.projet_id
    LEFT JOIN alias a ON a.personne_id = r.auteur
    LEFT JOIN public.personnes pe ON pe.id = r.auteur
    WHERE r.source = p_source AND r.integre_le IS NULL
    UNION ALL
    SELECT rv.cree_le, jsonb_strip_nulls(jsonb_build_object(
      'id', 'site-c-' || rv.id, 'maj_le', rv.cree_le, 'maj_par', a.alias, 'provenance', 'site', 'action', 'candidature',
      'mission', nullif(split_part(p.ref_externe, ':mission:', 2), ''), 'role', rv.objet ->> 'role',
      'texte', rv.justification, 'auteur', CASE WHEN a.alias IS NULL THEN pe.nom END))
    FROM public.revue rv
    JOIN public.projets p ON p.id = rv.projet_id AND (p.id = v_racine OR p.parent_id = v_racine)
    LEFT JOIN alias a ON a.personne_id = (rv.objet ->> 'personne')::uuid
    LEFT JOIN public.personnes pe ON pe.id = (rv.objet ->> 'personne')::uuid
    WHERE rv.type = 'candidature' AND rv.statut = 'en_attente')
  SELECT jsonb_build_object('schema_version', '1.0', 'type', 'retours', 'source', p_source,
           'depuis', (SELECT min(quand) FROM r), 'genere_le', now(),
           'retours', COALESCE((SELECT jsonb_agg(o ORDER BY quand) FROM r), '[]'::jsonb))
    INTO v;
  UPDATE public.pilote_retours SET transmis_le = now() WHERE source = p_source AND integre_le IS NULL AND transmis_le IS NULL;
  PERFORM public.noter(v_acteur, 'humain', 'journal_retours_pilote', 'pilote', p_source, NULL,
                       jsonb_build_object('retours', jsonb_array_length(v -> 'retours')));
  RETURN v;
END;
$$;


REVOKE ALL ON FUNCTION public.curseur_ctg(text), public.noter_curseur_ctg(text, timestamptz),
  public.integrer_retours_ctg(uuid, uuid, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.curseur_ctg(text), public.noter_curseur_ctg(text, timestamptz),
  public.integrer_retours_ctg(uuid, uuid, jsonb) TO service_role;
