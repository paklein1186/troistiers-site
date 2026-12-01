-- Contrat du Pilote 1.2 (option A, décision de PA du 1er décembre 2026) : paquets « communications » et « opportunites ».
-- L'artefact Pilote ajoute à son export, sous trois clés facultatives, ce qui sert à la diffusion :
--   communications : les posts publiables (validés, programmés ou publiés ; jamais « interne » ni sensibles) ;
--   opportunites   : les appels à projets et événements externes ouverts (sans notation, rapprochement ni premier pas) ;
--   fiches         : les fiches de capitalisation déjà partagées.
-- La base les garde et les montre selon le gradient : public (N0), adhérents (N2). Rien n'est supprimé parce qu'il est
-- absent d'un export ; une suppression se signale par « supprime: true » (règles du contrat v1).
-- Import séparé (importer_pilote_com), appelé par le site après importer_pilote_missions, derrière les interrupteurs
-- pilote.fonctions.communications et pilote.fonctions.opportunites de communaute.yaml.

CREATE TABLE public.pilote_communications (
  source text NOT NULL,
  ref text NOT NULL,
  titre text NOT NULL CHECK (length(titre) BETWEEN 1 AND 300),
  texte text CHECK (length(texte) <= 20000),
  resume text CHECK (length(resume) <= 2000),
  ligne text,                 -- lieu, capitalisation, evenement, chantier, gt, plateforme, portes_ouvertes, newsletter, agenda_reseau, forum, opportunite, express
  statut text NOT NULL CHECK (statut IN ('validated', 'scheduled', 'published')),
  diffusion text NOT NULL CHECK (diffusion IN ('public', 'whatsapp')),
  publics text[] NOT NULL DEFAULT '{}',
  date_prevue date,
  publie_le timestamptz,
  visuel_url text CHECK (visuel_url ~ '^https://'),
  lien text CHECK (lien ~ '^https?://'),
  liens jsonb NOT NULL DEFAULT '[]'::jsonb,
  lieu jsonb,
  niveau_min int NOT NULL CHECK (niveau_min IN (0, 2)),
  maj_le timestamptz NOT NULL,
  importe_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (source, ref)
);
CREATE INDEX pilote_communications_date ON public.pilote_communications (publie_le DESC, date_prevue DESC);
ALTER TABLE public.pilote_communications ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.pilote_opportunites (
  source text NOT NULL,
  ref text NOT NULL,
  nom text NOT NULL CHECK (length(nom) BETWEEN 1 AND 300),
  court text CHECK (length(court) <= 2000),
  url text CHECK (url ~ '^https?://'),
  plateforme text,
  type text NOT NULL CHECK (type IN ('appel', 'evenement_externe')),
  statut text NOT NULL CHECK (statut IN ('new', 'explore', 'kept', 'done', 'dropped')),
  axe text,
  echeance date,
  echeance_libelle text,
  maj_le timestamptz NOT NULL,
  importe_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (source, ref)
);
ALTER TABLE public.pilote_opportunites ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.pilote_fiches (
  source text NOT NULL,
  ref text NOT NULL,
  titre text NOT NULL CHECK (length(titre) BETWEEN 1 AND 300),
  resume text CHECK (length(resume) <= 2000),
  lien text CHECK (lien ~ '^https?://'),
  pdf text CHECK (pdf ~ '^https?://'),
  maj_le timestamptz NOT NULL,
  importe_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (source, ref)
);
ALTER TABLE public.pilote_fiches ENABLE ROW LEVEL SECURITY;
-- Aucune politique : ces tables ne se lisent que par les fonctions ci-dessous.

-- Le contrat 1.2 connaît ces trois clés : elles ne sont plus signalées comme « champs ignorés » par l'import principal.
CREATE OR REPLACE FUNCTION public.pilote_champs_v1()
RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT '{
    "racine": ["schema_version", "exported_at", "contrat", "artefact", "titre", "tasks", "missions", "absences", "proposals",
               "journal", "hebdo_points", "config", "communications", "opportunites", "fiches"],
    "tasks": ["id", "title", "status", "chantier", "mission", "pilot", "contributors", "start", "end", "milestone", "deps",
              "estimate_h", "notes", "notes_liste", "subtasks", "source", "dedup_key", "created_at", "updated_at", "updated_by",
              "maj_le", "maj_par", "provenance", "supprime", "motif", "fusionnee_dans", "dernier_journal", "titre"],
    "missions": ["id", "name", "type", "statut", "lieu", "referent", "aliases", "context_md", "requests_md", "next_actions",
                 "sources", "last_activity", "created_at", "updated_at", "updated_by", "maj_le", "maj_par", "provenance", "supprime",
                 "motif", "fusionnee_dans", "dernier_journal", "titre"],
    "absences": ["id", "who", "label", "start", "end", "source", "created_by", "created_at", "synced_at",
                 "maj_le", "maj_par", "provenance", "supprime", "motif", "fusionnee_dans", "titre"],
    "proposals": ["id", "kind", "status", "author", "auto", "confidence", "priority", "mission", "chantier", "task_id",
                  "task", "patch", "text", "note", "reason", "reason_reject", "excerpt", "source", "dedup_key", "result_task",
                  "keep_id", "drop_id", "adjusted", "created_at", "decided_at", "decided_by", "maj_le", "maj_par", "provenance",
                  "supprime"],
    "journal": ["id", "ts", "type", "op", "who", "summary", "task_id", "source", "before", "after", "undone_at",
                "maj_le", "maj_par", "provenance", "supprime"]
  }'::jsonb;
$$;

-- Lien http(s) ou rien (un lien d'une autre forme n'est jamais gardé).
CREATE FUNCTION public.lien_web(p text, p_https_seul boolean DEFAULT false)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN p ~ CASE WHEN p_https_seul THEN '^https://\S+$' ELSE '^https?://\S+$' END THEN left(p, 1000) END;
$$;

CREATE FUNCTION public.importer_pilote_com(p_source text, p_export jsonb, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  n_com int := 0; n_opp int := 0; n_fic int := 0; n_sup int := 0; n int;
  v_ecartes int := 0;
BEGIN
  IF public.niveau_reseau(v_acteur) < 5 AND NOT (auth.uid() IS NULL AND p_acteur IS NULL AND public.appel_serveur()) THEN
    RAISE EXCEPTION 'réservé à la coordination' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF COALESCE(split_part(p_export ->> 'schema_version', '.', 1), '') <> '1' THEN
    RAISE EXCEPTION 'export du Pilote v1 attendu' USING ERRCODE = 'check_violation';
  END IF;

  -- Communications : seules les publiables entrent ; une communication redevenue interne, sensible ou abandonnée est retirée.
  WITH x AS (
    SELECT c, c ->> 'id' AS ref,
      (c ->> 'supprime')::boolean IS TRUE
        OR COALESCE(c ->> 'statut', '') NOT IN ('validated', 'scheduled', 'published')
        OR COALESCE(c ->> 'diffusion', '') NOT IN ('public', 'whatsapp')
        OR (c ->> 'sensible')::boolean IS TRUE
        OR COALESCE(btrim(c ->> 'titre'), '') = '' AS retirer
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_export -> 'communications') = 'array' THEN p_export -> 'communications' ELSE '[]' END) c
    WHERE jsonb_typeof(c) = 'object' AND COALESCE(c ->> 'id', '') <> '' AND c ->> 'maj_le' IS NOT NULL
  ), sup AS (
    DELETE FROM public.pilote_communications pc USING x WHERE x.retirer AND pc.source = p_source AND pc.ref = x.ref RETURNING 1
  ), ins AS (
    INSERT INTO public.pilote_communications AS pc (source, ref, titre, texte, resume, ligne, statut, diffusion, publics, date_prevue,
      publie_le, visuel_url, lien, liens, lieu, niveau_min, maj_le)
    SELECT p_source, x.ref, left(btrim(c ->> 'titre'), 300), left(c ->> 'texte', 20000), left(c ->> 'resume', 2000), c ->> 'ligne',
      c ->> 'statut', c ->> 'diffusion',
      COALESCE(ARRAY(SELECT left(v, 100) FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(c -> 'publics') = 'array' THEN c -> 'publics' ELSE '[]' END) v), '{}'),
      CASE WHEN c ->> 'date' ~ '^\d{4}-\d{2}-\d{2}' THEN left(c ->> 'date', 10)::date END,
      CASE WHEN c ->> 'publie_le' ~ '^\d{4}-\d{2}-\d{2}' THEN (c ->> 'publie_le')::timestamptz END,
      public.lien_web(c ->> 'visuel_url', true), public.lien_web(c ->> 'lien'),
      COALESCE((SELECT jsonb_agg(jsonb_build_object('url', public.lien_web(l ->> 'url'), 'label', left(COALESCE(l ->> 'label', l ->> 'url'), 200)))
                FROM jsonb_array_elements(CASE WHEN jsonb_typeof(c -> 'liens') = 'array' THEN c -> 'liens' ELSE '[]' END) l
                WHERE public.lien_web(l ->> 'url') IS NOT NULL), '[]'::jsonb),
      CASE WHEN jsonb_typeof(c -> 'lieu') = 'object' AND COALESCE(c -> 'lieu' ->> 'nom', '') <> ''
           THEN jsonb_strip_nulls(jsonb_build_object('nom', left(c -> 'lieu' ->> 'nom', 200), 'url', public.lien_web(c -> 'lieu' ->> 'url'))) END,
      -- Public (N0) : diffusion publique et ouverte au grand public (ou sans public précisé) ; sinon réservée aux adhérents (N2).
      CASE WHEN c ->> 'diffusion' = 'public'
             AND (jsonb_typeof(c -> 'publics') IS DISTINCT FROM 'array' OR jsonb_array_length(c -> 'publics') = 0
                  OR (c -> 'publics') @> '["Grand public"]'
                  OR NOT (c -> 'publics') <@ '["Membres de Trois-Tiers"]') THEN 0 ELSE 2 END,
      (c ->> 'maj_le')::timestamptz
    FROM x WHERE NOT x.retirer
    ON CONFLICT (source, ref) DO UPDATE SET titre = EXCLUDED.titre, texte = EXCLUDED.texte, resume = EXCLUDED.resume, ligne = EXCLUDED.ligne,
      statut = EXCLUDED.statut, diffusion = EXCLUDED.diffusion, publics = EXCLUDED.publics, date_prevue = EXCLUDED.date_prevue,
      publie_le = EXCLUDED.publie_le, visuel_url = EXCLUDED.visuel_url, lien = EXCLUDED.lien, liens = EXCLUDED.liens, lieu = EXCLUDED.lieu,
      niveau_min = EXCLUDED.niveau_min, maj_le = EXCLUDED.maj_le, importe_le = now()
    WHERE EXCLUDED.maj_le >= pc.maj_le
    RETURNING 1
  )
  SELECT (SELECT count(*) FROM ins), (SELECT count(*) FROM sup), (SELECT count(*) FROM x WHERE x.retirer) INTO n_com, n, v_ecartes;
  n_sup := n_sup + n;

  -- Opportunités : appels à projets et événements externes ; un autre type est ignoré (il reste dans l'artefact).
  WITH x AS (
    SELECT o, o ->> 'id' AS ref,
      (o ->> 'supprime')::boolean IS TRUE OR COALESCE(o ->> 'type', '') NOT IN ('appel', 'evenement_externe')
        OR COALESCE(o ->> 'statut', '') NOT IN ('new', 'explore', 'kept', 'done', 'dropped') OR COALESCE(btrim(o ->> 'nom'), '') = '' AS retirer
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_export -> 'opportunites') = 'array' THEN p_export -> 'opportunites' ELSE '[]' END) o
    WHERE jsonb_typeof(o) = 'object' AND COALESCE(o ->> 'id', '') <> '' AND o ->> 'maj_le' IS NOT NULL
  ), sup AS (
    DELETE FROM public.pilote_opportunites po USING x WHERE x.retirer AND po.source = p_source AND po.ref = x.ref RETURNING 1
  ), ins AS (
    INSERT INTO public.pilote_opportunites AS po (source, ref, nom, court, url, plateforme, type, statut, axe, echeance, echeance_libelle, maj_le)
    SELECT p_source, x.ref, left(btrim(o ->> 'nom'), 300), left(o ->> 'court', 2000), public.lien_web(o ->> 'url'), left(o ->> 'plateforme', 200),
      o ->> 'type', o ->> 'statut', left(o ->> 'axe', 50),
      CASE WHEN o ->> 'echeance' ~ '^\d{4}-\d{2}-\d{2}' THEN left(o ->> 'echeance', 10)::date END, left(o ->> 'echeance_libelle', 200),
      (o ->> 'maj_le')::timestamptz
    FROM x WHERE NOT x.retirer
    ON CONFLICT (source, ref) DO UPDATE SET nom = EXCLUDED.nom, court = EXCLUDED.court, url = EXCLUDED.url, plateforme = EXCLUDED.plateforme,
      type = EXCLUDED.type, statut = EXCLUDED.statut, axe = EXCLUDED.axe, echeance = EXCLUDED.echeance,
      echeance_libelle = EXCLUDED.echeance_libelle, maj_le = EXCLUDED.maj_le, importe_le = now()
    WHERE EXCLUDED.maj_le >= po.maj_le
    RETURNING 1
  )
  SELECT (SELECT count(*) FROM ins), (SELECT count(*) FROM sup) INTO n_opp, n;
  n_sup := n_sup + n;

  -- Fiches de capitalisation partagées.
  WITH x AS (
    SELECT f, f ->> 'id' AS ref, (f ->> 'supprime')::boolean IS TRUE OR COALESCE(btrim(f ->> 'titre'), '') = '' AS retirer
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_export -> 'fiches') = 'array' THEN p_export -> 'fiches' ELSE '[]' END) f
    WHERE jsonb_typeof(f) = 'object' AND COALESCE(f ->> 'id', '') <> '' AND f ->> 'maj_le' IS NOT NULL
  ), sup AS (
    DELETE FROM public.pilote_fiches pf USING x WHERE x.retirer AND pf.source = p_source AND pf.ref = x.ref RETURNING 1
  ), ins AS (
    INSERT INTO public.pilote_fiches AS pf (source, ref, titre, resume, lien, pdf, maj_le)
    SELECT p_source, x.ref, left(btrim(f ->> 'titre'), 300), left(f ->> 'resume', 2000), public.lien_web(f ->> 'lien'), public.lien_web(f ->> 'pdf'),
      (f ->> 'maj_le')::timestamptz
    FROM x WHERE NOT x.retirer
    ON CONFLICT (source, ref) DO UPDATE SET titre = EXCLUDED.titre, resume = EXCLUDED.resume, lien = EXCLUDED.lien, pdf = EXCLUDED.pdf,
      maj_le = EXCLUDED.maj_le, importe_le = now()
    WHERE EXCLUDED.maj_le >= pf.maj_le
    RETURNING 1
  )
  SELECT (SELECT count(*) FROM ins), (SELECT count(*) FROM sup) INTO n_fic, n;
  n_sup := n_sup + n;

  RETURN jsonb_build_object('communications', n_com, 'opportunites', n_opp, 'fiches', n_fic, 'retirees', n_sup,
                            'communications_non_publiables', v_ecartes);
END;
$$;

-- Dernières communications visibles par la personne (anonyme = public).
CREATE FUNCTION public.communications_visibles(p_acteur uuid DEFAULT NULL, p_limite int DEFAULT 20, p_ligne text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(to_jsonb(c) - 'source' - 'importe_le' - 'maj_le' ORDER BY c.quand DESC), '[]'::jsonb)
  FROM (
    SELECT pc.*, COALESCE(pc.publie_le, pc.date_prevue::timestamptz) AS quand
    FROM public.pilote_communications pc
    WHERE pc.niveau_min <= public.niveau_reseau(public.acteur(p_acteur))
      AND (pc.statut = 'published' OR (pc.date_prevue IS NOT NULL AND pc.date_prevue <= current_date))
      AND (p_ligne IS NULL OR pc.ligne = p_ligne)
    ORDER BY COALESCE(pc.publie_le, pc.date_prevue::timestamptz) DESC NULLS LAST
    LIMIT LEAST(GREATEST(COALESCE(p_limite, 20), 1), 100)
  ) c;
$$;

-- Appels à projets et événements externes encore ouverts : adhérents (N2) et plus. Les autres reçoivent seulement le nombre.
CREATE FUNCTION public.opportunites_visibles(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_ouvertes int;
BEGIN
  SELECT count(*) INTO v_ouvertes FROM public.pilote_opportunites
  WHERE statut IN ('new', 'explore', 'kept') AND (echeance IS NULL OR echeance >= current_date);
  IF public.niveau_reseau(public.acteur(p_acteur)) < 2 THEN
    RETURN jsonb_build_object('acces', false, 'ouvertes', v_ouvertes, 'liste', '[]'::jsonb);
  END IF;
  RETURN jsonb_build_object('acces', true, 'ouvertes', v_ouvertes, 'liste', (
    SELECT COALESCE(jsonb_agg(jsonb_build_object('ref', ref, 'nom', nom, 'court', court, 'url', url, 'plateforme', plateforme,
             'type', type, 'axe', axe, 'echeance', echeance, 'echeance_libelle', echeance_libelle)
           ORDER BY echeance NULLS LAST, nom), '[]'::jsonb)
    FROM public.pilote_opportunites
    WHERE statut IN ('new', 'explore', 'kept') AND (echeance IS NULL OR echeance >= current_date)));
END;
$$;

CREATE FUNCTION public.fiches_capitalisation()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('ref', ref, 'titre', titre, 'resume', resume, 'lien', lien, 'pdf', pdf, 'maj_le', maj_le)
         ORDER BY maj_le DESC), '[]'::jsonb)
  FROM public.pilote_fiches;
$$;

REVOKE ALL ON FUNCTION public.importer_pilote_com(text, jsonb, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.importer_pilote_com(text, jsonb, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.communications_visibles(uuid, int, text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.opportunites_visibles(uuid) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.fiches_capitalisation() TO anon, authenticated, service_role;
