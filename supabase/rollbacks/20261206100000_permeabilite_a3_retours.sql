-- Retour en arrière de 20261206100000_permeabilite_a3_retours.sql (perméabilité, étape 3). Les états vus sur ChangeTheGame,
-- les événements et les curseurs sont effacés ; les heures et les retours du Pilote déjà reçus restent (provenance oubliée).
BEGIN;
DROP FUNCTION IF EXISTS public.integrer_retours_ctg(uuid, uuid, jsonb);
DROP FUNCTION IF EXISTS public.noter_curseur_ctg(text, timestamptz);
DROP FUNCTION IF EXISTS public.curseur_ctg(text);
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
      'id', 'site-r-' || r.id, 'maj_le', r.cree_le, 'maj_par', a.alias, 'provenance', 'site', 'action', r.action,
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

DROP TABLE IF EXISTS public.taches_ctg, public.evenements_ctg, public.curseurs_ctg;
ALTER TABLE public.pilote_retours DROP COLUMN IF EXISTS provenance, DROP COLUMN IF EXISTS ref_ctg;
COMMIT;
