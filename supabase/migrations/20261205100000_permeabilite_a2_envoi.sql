-- Perméabilité Pilote ↔ base ↔ ChangeTheGame, étape 2 : ce que la base laisse partir vers la quête d'un projet
-- (décision de PA du 4/12). Le serveur du site lit contenu_ctg(), l'envoie à guild-quest-sync (classe, tasks_push,
-- register_push : contrat de guild-quest-sync sur main de changethegame, commit 109cec87), puis note l'envoi. Rien ne part sans quête reliée par la publication automatique ni
-- si la face du projet ne peut pas devenir une quête (sensible, réservé à l'équipe, plafond de l'étape) : c'est la même
-- règle que pour la face et les besoins (visibilite_quete).
-- Retour en arrière : supabase/rollbacks/20261205100000_permeabilite_a2_envoi.sql

-- Code de chaque classe chez ChangeTheGame (guild_quest_classes de la guilde ; communaute.yaml › quetes › classes › ctg).
ALTER TABLE public.classes_quete ADD COLUMN code_ctg text CHECK (code_ctg ~ '^[a-z0-9_]{2,40}$');
UPDATE public.classes_quete SET code_ctg = CASE code
  WHEN 'mission' THEN 'missions' WHEN 'structurant' THEN 'projet_structurant'
  WHEN 'groupe_travail' THEN 'groupe_de_travail' WHEN 'socle' THEN 'socle' END;

-- regler_classes_quete lit aussi « ctg ».
CREATE OR REPLACE FUNCTION public.regler_classes_quete(p jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  k text; v jsonb; t text; r text;
BEGIN
  IF jsonb_typeof(p -> 'classes') <> 'object' THEN
    RAISE EXCEPTION 'classes attendues' USING ERRCODE = 'check_violation';
  END IF;
  DELETE FROM classes_correspondances;
  UPDATE projets SET classe = NULL WHERE classe IS NOT NULL AND NOT (p -> 'classes') ? classe;
  DELETE FROM classes_quete WHERE NOT (p -> 'classes') ? code;
  FOR k, v IN SELECT * FROM jsonb_each(p -> 'classes') LOOP
    INSERT INTO classes_quete (code, libelle, sensibilite, visibilite_ctg, quete_longue, ordre, code_ctg)
    VALUES (k, v ->> 'libelle', v ->> 'sensibilite', v ->> 'visibilite_ctg', COALESCE((v ->> 'quete_longue')::boolean, false),
            COALESCE((v ->> 'ordre')::int, 0), nullif(v ->> 'ctg', ''))
    ON CONFLICT (code) DO UPDATE SET libelle = EXCLUDED.libelle, sensibilite = EXCLUDED.sensibilite,
      visibilite_ctg = EXCLUDED.visibilite_ctg, quete_longue = EXCLUDED.quete_longue, ordre = EXCLUDED.ordre,
      code_ctg = EXCLUDED.code_ctg;
  END LOOP;
  FOR t, v IN SELECT * FROM jsonb_each(COALESCE(p -> 'correspondances', '{}'::jsonb)) LOOP
    IF t NOT IN ('familles', 'chantiers', 'natures') THEN CONTINUE; END IF;
    FOR k, r IN SELECT key, value #>> '{}' FROM jsonb_each(v) LOOP
      INSERT INTO classes_correspondances (type, ref, classe)
      VALUES (rtrim(t, 's'), k, nullif(r, 'aucune'));
    END LOOP;
  END LOOP;
END;
$$;

-- Mémoire du dernier envoi : empreinte du contenu, personnes inscrites et tâches envoyées par le site (pour retirer
-- celles qui sortent : ChangeTheGame ne retire une tâche que si on le lui dit).
ALTER TABLE public.projets
  ADD COLUMN ctg_contenu_empreinte text,
  ADD COLUMN ctg_registre_envoye uuid[] NOT NULL DEFAULT '{}',
  ADD COLUMN ctg_taches_envoyees uuid[] NOT NULL DEFAULT '{}',
  ADD COLUMN ctg_contenu_le timestamptz,
  ADD COLUMN ctg_contenu_erreur text;

-- Contenu d'un projet pour sa quête. NULL : rien à envoyer (pas de quête reliée, ou face qui ne peut pas être une quête).
--   classe   : code chez ChangeTheGame (null = aucune classe) ;
--   taches   : toutes les tâches du projet (hors absences) : id, titre, visibilité, statut (codes de CTG), échéance,
--              ordre, assignes ;
--              jamais les notes ni les sous-tâches. Une tâche interne ne se lit, chez CTG, qu'au niveau équipe (N4).
--   registre : le registre du projet, sauf ce qui vient de ChangeTheGame (il le sait déjà) ;
--   taches_retirees : tâches envoyées au dernier envoi qui n'existent plus (à effacer chez CTG) ;
--   retires  : personnes inscrites par le site au dernier envoi qui n'y sont plus.
CREATE FUNCTION public.contenu_ctg(p_projet uuid)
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
          'statut', CASE x.statut WHEN 'en_cours' THEN 'IN_PROGRESS' WHEN 'fait' THEN 'DONE' ELSE 'TODO' END,
          'echeance', x.echeance, 'ordre', x.ordre, 'assignes', x.responsables) ORDER BY x.ordre)
      FROM (SELECT t.id, t.titre, t.visibilite, t.statut, t.echeance,
                   (row_number() OVER (ORDER BY t.echeance NULLS LAST, t.cree_le, t.id))::int AS ordre,
                   COALESCE((SELECT jsonb_agg(DISTINCT u) FROM unnest(array_append(t.responsables, t.responsable)) u
                             WHERE u IS NOT NULL AND EXISTS (SELECT 1 FROM personnes pe WHERE pe.id = u)), '[]'::jsonb) AS responsables
            FROM taches t WHERE t.projet_id = p.id AND NOT t.absence) x), '[]'::jsonb),
    'taches_retirees', COALESCE((SELECT jsonb_agg(u ORDER BY u) FROM unnest(p.ctg_taches_envoyees) u
                                 WHERE u NOT IN (SELECT t.id FROM taches t WHERE t.projet_id = p.id AND NOT t.absence)), '[]'::jsonb),
    'registre', COALESCE((SELECT jsonb_agg(jsonb_build_object('profil_id', reg.personne_id, 'niveau', reg.niveau, 'fin', reg.fin)
                                           ORDER BY reg.personne_id) FROM reg), '[]'::jsonb),
    'retires', COALESCE((SELECT jsonb_agg(u ORDER BY u) FROM unnest(p.ctg_registre_envoye) u
                         WHERE u NOT IN (SELECT personne_id FROM reg)), '[]'::jsonb),
    'empreinte', p.ctg_contenu_empreinte)
  FROM p;
$$;

-- Projets dont le contenu peut partir (mêmes conditions que contenu_ctg).
CREATE FUNCTION public.projets_contenu_ctg()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(p.id ORDER BY p.id), '[]'::jsonb) FROM projets p
  WHERE p.ctg_lien_auto AND p.ctg_quete_id IS NOT NULL AND public.visibilite_quete(p) IS NOT NULL;
$$;

-- Noter un envoi (ou son erreur). p_envoyes, p_taches : personnes du registre et tâches envoyées ; NULL = inchangé.
CREATE FUNCTION public.noter_contenu_ctg(p_projet uuid, p_empreinte text, p_envoyes uuid[], p_taches uuid[], p_erreur text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM set_config('tt.publication_auto', 'on', true);
  UPDATE projets SET
    ctg_contenu_empreinte = CASE WHEN p_erreur IS NULL THEN p_empreinte ELSE ctg_contenu_empreinte END,
    ctg_registre_envoye = COALESCE(p_envoyes, ctg_registre_envoye),
    ctg_taches_envoyees = COALESCE(p_taches, ctg_taches_envoyees),
    ctg_contenu_le = now(), ctg_contenu_erreur = left(p_erreur, 500)
  WHERE id = p_projet;
  PERFORM set_config('tt.publication_auto', 'off', true);
END;
$$;

-- Correctif de l'étape 1 : sans personne identifiée (appel serveur sans acteur), une condition restée indéterminée
-- (NULL) laissait passer regler_registre et declarer_heures. Elle compte maintenant comme « non ». Les retours du
-- serveur (provenance ctg, pilote, automatique) restent permis sans personne : c'est maintenant écrit.
CREATE OR REPLACE FUNCTION public.regler_registre(p_projet uuid, p_personne uuid, p_niveau text, p_fin timestamptz DEFAULT NULL,
                                      p_provenance text DEFAULT 'site', p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_gere boolean;
  v_avant text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM projets WHERE id = p_projet) THEN
    RAISE EXCEPTION 'projet inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  IF p_niveau IS NOT NULL AND public.rang_registre(p_niveau) IS NULL THEN
    RAISE EXCEPTION 'niveau inconnu : %', p_niveau USING ERRCODE = 'check_violation';
  END IF;
  IF p_provenance NOT IN ('site', 'ctg', 'pilote', 'automatique') THEN
    RAISE EXCEPTION 'provenance inconnue' USING ERRCODE = 'check_violation';
  END IF;
  IF p_provenance <> 'site' AND NOT (auth.uid() IS NULL AND public.appel_serveur()) THEN
    RAISE EXCEPTION 'provenance réservée au serveur' USING ERRCODE = 'insufficient_privilege';
  END IF;
  -- Retour depuis ChangeTheGame, le Pilote ou l'automate (provenance autre que site) : le serveur seul, vérifié plus haut.
  v_gere := p_provenance <> 'site' OR public.niveau_reseau(v_acteur) >= 5 OR public.a_droit(v_acteur, p_projet, 'gerer');
  SELECT niveau INTO v_avant FROM projet_registre WHERE projet_id = p_projet AND personne_id = p_personne;
  -- Soi-même : s'inscrire en suivi, ou se retirer (quel que soit son niveau).
  IF NOT v_gere AND NOT COALESCE(p_personne = v_acteur AND (p_niveau IS NULL
                         OR (p_niveau = 'suivi' AND COALESCE(v_avant, 'suivi') = 'suivi')), false) THEN
    RAISE EXCEPTION 'réservé à l''équipe du projet' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF p_niveau IS NULL THEN
    DELETE FROM projet_registre WHERE projet_id = p_projet AND personne_id = p_personne;
  ELSE
    INSERT INTO projet_registre (projet_id, personne_id, niveau, provenance, fin)
    VALUES (p_projet, p_personne, p_niveau, p_provenance, p_fin)
    ON CONFLICT (projet_id, personne_id) DO UPDATE
      SET niveau = EXCLUDED.niveau, provenance = EXCLUDED.provenance, fin = EXCLUDED.fin, maj_le = now();
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'registre_projet', 'projet', p_projet::text,
                       jsonb_build_object('personne', p_personne, 'niveau', v_avant),
                       jsonb_build_object('personne', p_personne, 'niveau', p_niveau, 'provenance', p_provenance));
END;
$$;

CREATE OR REPLACE FUNCTION public.declarer_heures(p_tache uuid, p_heures numeric, p_jour date DEFAULT NULL, p_note text DEFAULT NULL,
                                       p_personne uuid DEFAULT NULL, p_provenance text DEFAULT 'site',
                                       p_ref_externe text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_personne uuid := COALESCE(p_personne, v_acteur);
  t public.taches;
  v_id uuid;
  v_serveur boolean := auth.uid() IS NULL AND public.appel_serveur();
BEGIN
  SELECT * INTO t FROM taches WHERE id = p_tache;
  IF NOT FOUND THEN RAISE EXCEPTION 'tâche inconnue' USING ERRCODE = 'no_data_found'; END IF;
  IF p_provenance NOT IN ('site', 'ctg', 'pilote') OR (p_provenance <> 'site' AND NOT v_serveur) THEN
    RAISE EXCEPTION 'provenance réservée au serveur' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF NOT v_serveur OR p_provenance = 'site' THEN
    IF NOT (public.niveau_reseau(v_acteur) >= 5 OR public.a_droit(v_acteur, t.projet_id, 'gerer')
            OR COALESCE(v_personne = v_acteur AND (v_acteur = t.responsable OR v_acteur = ANY (t.responsables)
                OR EXISTS (SELECT 1 FROM public.registre_projet(t.projet_id) r
                           WHERE r.personne_id = v_acteur AND public.rang_registre(r.niveau) >= 3)), false)) THEN
      RAISE EXCEPTION 'réservé aux personnes qui travaillent sur le projet' USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;
  INSERT INTO heures_taches (tache_id, personne_id, heures, jour, note, provenance, ref_externe)
  VALUES (p_tache, v_personne, p_heures, COALESCE(p_jour, current_date), nullif(trim(p_note), ''), p_provenance,
          nullif(p_ref_externe, ''))
  ON CONFLICT (provenance, ref_externe) DO UPDATE SET heures = EXCLUDED.heures, jour = EXCLUDED.jour, note = EXCLUDED.note
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.contenu_ctg(uuid), public.projets_contenu_ctg(), public.noter_contenu_ctg(uuid, text, uuid[], uuid[], text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.contenu_ctg(uuid), public.projets_contenu_ctg(), public.noter_contenu_ctg(uuid, text, uuid[], uuid[], text)
  TO service_role;
