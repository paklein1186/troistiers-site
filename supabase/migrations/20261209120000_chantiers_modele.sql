-- Chantiers, composant 1 du handbook « Process des chantiers » (PA et Yann, 8/12/2026).
--
-- Le Pilote capte des signaux, la coordination les qualifie en chantiers, le référent publie, une quête ChangeTheGame
-- peut être activée pour un chantier qualifié. Une information, une seule base : d'une quête, la base ne garde que
-- son identifiant (ctg_quest_id) ; tout le reste est lu chez ChangeTheGame à l'affichage.
--
-- Contenu :
--   chantiers               fiche (type, statut, niveau d'affichage, synthèse, partie publique, capitalisation,
--                           ctg_quest_id), provenance + origine_id (d'où vient la fiche au lancement du pont) ;
--   chantier_alias          anciens identifiants d'une fiche fusionnée dans une autre ;
--   chantier_membres        référent (un seul) et parties prenantes ;
--   signaux                 ce que capte le Pilote, et les apports « Nourrir le Pilote » (signés, horodatés) ;
--                           salle d'attente = signaux en attente, coordination seule ;
--   chantier_mises_a_jour   mises à jour publiées sur la fiche ;
--   chantier_actions        prochaines actions (tant qu'il n'y a pas de quête) ;
--   file_publication        onglet « À publier » / file « À valider » du référent (vers la fiche ou vers un champ
--                           de la quête ; périmée si la quête a changé depuis la proposition) ;
--   journal_transition      décisions du lancement du pont (lier, fusionner, créer, écarter), à blanc ou réelles,
--                           par lot, avec annulation ;
--   reglages_chantiers      réglages en attente de PA (seuil de rattachement automatique, « Nourrir » général).
--
-- Grille de lecture (section 6 du handbook) : public < membre (N2) < partie prenante < référent < coordination (N5).
-- Niveau d'affichage d'un chantier : sensible (coordination seule), parties_prenantes (défaut), membres, public.
-- Aucun accès direct aux tables : tout passe par les fonctions ci-dessous.

CREATE TABLE public.chantiers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  titre text NOT NULL CHECK (length(trim(titre)) BETWEEN 1 AND 200),
  type text CHECK (type IN ('gt', 'mission_interne', 'mission_accompagnants', 'piste', 'opportunite')),
  type_confirme boolean NOT NULL DEFAULT false,         -- une quête née sur CTG attend la confirmation du type
  statut text NOT NULL DEFAULT 'a_qualifier'
    CHECK (statut IN ('a_qualifier', 'qualifie', 'en_sommeil', 'clos', 'ecarte')),
  niveau_affichage text NOT NULL DEFAULT 'parties_prenantes'
    CHECK (niveau_affichage IN ('sensible', 'parties_prenantes', 'membres', 'public')),
  synthese text,                                        -- synthèse interne (parties prenantes)
  partie_publique text,                                 -- ce qui est montré au-delà des parties prenantes
  capitalisation text,
  ctg_quest_id uuid UNIQUE,                             -- seul champ de la quête gardé ici
  provenance text NOT NULL DEFAULT 'manuel'
    CHECK (provenance IN ('pilote', 'base', 'ctg', 'signal', 'manuel')),
  origine_id text,                                      -- identifiant dans la source (mission du Pilote, projet, quête)
  projet_id uuid REFERENCES public.projets(id) ON DELETE SET NULL,   -- ancien projet de la base, s'il y en a un
  qualifie_par uuid REFERENCES public.personnes(id),
  qualifie_le timestamptz,
  clos_le timestamptz,
  cree_par uuid REFERENCES public.personnes(id),
  cree_le timestamptz NOT NULL DEFAULT now(),
  maj_le timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provenance, origine_id)
);

CREATE TABLE public.chantier_alias (
  ancien_id uuid PRIMARY KEY,
  chantier_id uuid NOT NULL REFERENCES public.chantiers(id) ON DELETE CASCADE,
  provenance text,
  origine_id text,
  titre text,
  fusionne_par uuid REFERENCES public.personnes(id),
  fusionne_le timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.chantier_membres (
  chantier_id uuid NOT NULL REFERENCES public.chantiers(id) ON DELETE CASCADE,
  personne_id uuid NOT NULL REFERENCES public.personnes(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('referent', 'partie_prenante')),
  ajoute_par uuid REFERENCES public.personnes(id),
  ajoute_le timestamptz NOT NULL DEFAULT now(),
  informe_le timestamptz,                               -- prévenue avant d'apparaître sur la quête
  PRIMARY KEY (chantier_id, personne_id)
);
CREATE UNIQUE INDEX chantier_un_referent ON public.chantier_membres (chantier_id) WHERE role = 'referent';

CREATE TABLE public.signaux (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source text NOT NULL CHECK (source IN ('compte_rendu', 'transcription', 'mail', 'document', 'canal',
                                         'apport_direct', 'ctg', 'import')),
  titre text,
  contenu text,
  lien text,
  auteur_id uuid REFERENCES public.personnes(id),       -- apport direct : la personne qui l'a signé
  empreinte text,                                       -- apport direct : sha256 (auteur, date, contenu)
  recu_le timestamptz NOT NULL DEFAULT now(),
  chantier_id uuid REFERENCES public.chantiers(id) ON DELETE SET NULL,      -- rattaché
  chantier_suggere uuid REFERENCES public.chantiers(id) ON DELETE SET NULL, -- suggestion du Pilote
  confiance numeric CHECK (confiance BETWEEN 0 AND 1),
  proposition jsonb,                                    -- ce que le Pilote propose (champs d'un nouveau chantier…)
  statut text NOT NULL DEFAULT 'en_attente' CHECK (statut IN ('en_attente', 'rattache', 'ecarte')),
  rattache_auto boolean NOT NULL DEFAULT false,
  traite_par uuid REFERENCES public.personnes(id),
  traite_le timestamptz,
  provenance text,
  origine_id text,
  UNIQUE (provenance, origine_id),
  CHECK ((statut = 'rattache') = (chantier_id IS NOT NULL))
);

CREATE TABLE public.chantier_mises_a_jour (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chantier_id uuid NOT NULL REFERENCES public.chantiers(id) ON DELETE CASCADE,
  texte text NOT NULL,
  niveau text NOT NULL DEFAULT 'parties_prenantes' CHECK (niveau IN ('parties_prenantes', 'membres', 'public')),
  signal_id uuid REFERENCES public.signaux(id) ON DELETE SET NULL,
  publie_par uuid REFERENCES public.personnes(id),
  publie_le timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.chantier_actions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chantier_id uuid NOT NULL REFERENCES public.chantiers(id) ON DELETE CASCADE,
  titre text NOT NULL,
  echeance date,
  porteur_id uuid REFERENCES public.personnes(id),
  fait boolean NOT NULL DEFAULT false,
  provenance text,
  origine_id text,
  cree_par uuid REFERENCES public.personnes(id),
  cree_le timestamptz NOT NULL DEFAULT now(),
  UNIQUE (provenance, origine_id)
);

CREATE TABLE public.file_publication (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chantier_id uuid NOT NULL REFERENCES public.chantiers(id) ON DELETE CASCADE,
  cible text NOT NULL CHECK (cible IN ('synthese', 'partie_publique', 'mise_a_jour', 'ctg_champ')),
  champ text,                                           -- champ de la quête (cible ctg_champ)
  niveau text CHECK (niveau IN ('parties_prenantes', 'membres', 'public')),   -- mise à jour : niveau proposé
  contenu text NOT NULL,
  phrase_source text,                                   -- la phrase du signal qui justifie la proposition
  signal_id uuid REFERENCES public.signaux(id) ON DELETE SET NULL,
  quete_vue_le text,                                    -- version de la quête lue au moment de la proposition
  propose_par uuid REFERENCES public.personnes(id),     -- vide = le Pilote
  propose_le timestamptz NOT NULL DEFAULT now(),
  statut text NOT NULL DEFAULT 'propose'
    CHECK (statut IN ('propose', 'valide', 'ecrit', 'ecarte', 'perime')),
  texte_final text,
  decide_par uuid REFERENCES public.personnes(id),
  decide_le timestamptz,
  CHECK ((cible = 'ctg_champ') = (champ IS NOT NULL))
);

CREATE TABLE public.journal_transition (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  lot text NOT NULL,
  action text NOT NULL CHECK (action IN ('lier', 'fusionner', 'creer', 'ecarter')),
  a_blanc boolean NOT NULL DEFAULT true,
  sources jsonb NOT NULL DEFAULT '{}'::jsonb,           -- {"pilote": "...", "base": "uuid", "ctg": "uuid"}
  chantier_id uuid REFERENCES public.chantiers(id) ON DELETE SET NULL,
  champs jsonb,                                         -- fusion : source retenue champ par champ
  avant jsonb,
  apres jsonb,
  par uuid REFERENCES public.personnes(id),
  le timestamptz NOT NULL DEFAULT now(),
  annule_le timestamptz,
  annule_par uuid REFERENCES public.personnes(id)
);
CREATE INDEX journal_transition_lot ON public.journal_transition (lot);

CREATE TABLE public.reglages_chantiers (
  cle text PRIMARY KEY,
  valeur jsonb NOT NULL,
  note text
);
-- En attente de PA : tant que le seuil est vide, tout signal passe par la salle d'attente ; « Nourrir le Pilote »
-- général ouvert à partir de N3 (actifs, lieux, accompagnants), le plus prudent des deux choix proposés.
INSERT INTO public.reglages_chantiers (cle, valeur, note) VALUES
  ('seuil_rattachement', 'null', 'Confiance au-dessus de laquelle un signal est rattaché sans passer par la salle d''attente (en attente de PA).'),
  ('nourrir_general_niveau', '3', 'Niveau réseau minimal pour « Nourrir le Pilote » hors d''une fiche (en attente de PA : 2 = membres, 3 = actifs).');

ALTER TABLE public.chantiers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chantier_alias ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chantier_membres ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.signaux ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chantier_mises_a_jour ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chantier_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.file_publication ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_transition ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reglages_chantiers ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- Rôle d'une personne sur un chantier
-- ---------------------------------------------------------------------------
-- Rang : 0 public, 1 membre (N2), 2 partie prenante, 3 référent, 4 coordination (N5) ou serveur sans personne.
CREATE FUNCTION public.chantier_actuel(p_id uuid)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((SELECT chantier_id FROM public.chantier_alias WHERE ancien_id = p_id), p_id);
$$;

CREATE FUNCTION public.rang_chantier(p_personne uuid, p_chantier uuid)
RETURNS int LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN p_personne IS NULL THEN 0
    WHEN public.niveau_reseau(p_personne) >= 5 THEN 4
    ELSE GREATEST(
      CASE WHEN public.niveau_reseau(p_personne) >= 2 THEN 1 ELSE 0 END,
      COALESCE((SELECT CASE role WHEN 'referent' THEN 3 ELSE 2 END FROM public.chantier_membres
                WHERE chantier_id = p_chantier AND personne_id = p_personne), 0))
  END;
$$;

-- Rang de l'appelant : la personne (connectée, ou désignée par le serveur) ; le serveur seul compte comme coordination.
-- Le rôle est lu dans le jeton, sinon dans le rôle de session (pas current_user, qui vaut le propriétaire dans une
-- fonction SECURITY DEFINER) : « none » = connexion directe à la base (éditeur SQL), traitée comme le serveur.
CREATE FUNCTION public.rang_appelant(p_acteur uuid, p_chantier uuid)
RETURNS int LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN auth.uid() IS NULL AND p_acteur IS NULL
                   AND COALESCE(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
                                nullif(current_setting('request.jwt.claim.role', true), ''),
                                current_setting('role', true)) IN ('service_role', 'postgres', 'supabase_admin', 'none') THEN 4
              ELSE public.rang_chantier(public.acteur(p_acteur), p_chantier) END;
$$;

-- Rang minimal pour voir la fiche, selon le niveau d'affichage.
CREATE FUNCTION public.rang_lecture(p_niveau text)
RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_niveau WHEN 'public' THEN 0 WHEN 'membres' THEN 1 WHEN 'parties_prenantes' THEN 2 ELSE 4 END;
$$;

CREATE FUNCTION public.exiger_rang_chantier(p_acteur uuid, p_chantier uuid, p_rang int)
RETURNS uuid LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF public.rang_appelant(p_acteur, p_chantier) < p_rang THEN
    RAISE EXCEPTION 'action non permise sur ce chantier' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN public.acteur(p_acteur);
END;
$$;

-- ---------------------------------------------------------------------------
-- Lecture
-- ---------------------------------------------------------------------------
CREATE FUNCTION public.fiche_chantier(p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_id uuid := public.chantier_actuel(p_chantier);
  c public.chantiers;
  v_rang int;
  v jsonb;
BEGIN
  SELECT * INTO c FROM public.chantiers WHERE id = v_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  v_rang := public.rang_appelant(p_acteur, v_id);
  -- Sensible : coordination seule. Écarté : coordination seule.
  IF v_rang < public.rang_lecture(c.niveau_affichage)
     OR (c.niveau_affichage = 'sensible' AND v_rang < 4)
     OR (c.statut IN ('ecarte', 'a_qualifier') AND v_rang < 4 AND NOT (c.statut = 'a_qualifier' AND v_rang >= 2)) THEN
    RETURN NULL;
  END IF;
  v := jsonb_build_object('id', c.id, 'titre', c.titre, 'type', c.type, 'statut', c.statut,
    'niveau_affichage', c.niveau_affichage, 'partie_publique', c.partie_publique, 'ctg_quest_id', c.ctg_quest_id,
    'capitalisation', CASE WHEN c.statut = 'clos' OR v_rang >= 2 THEN c.capitalisation END,
    'rang', v_rang,
    'mises_a_jour', (SELECT COALESCE(jsonb_agg(jsonb_build_object('texte', m.texte, 'le', m.publie_le, 'niveau', m.niveau)
                                       ORDER BY m.publie_le DESC), '[]'::jsonb)
                     FROM public.chantier_mises_a_jour m
                     WHERE m.chantier_id = v_id AND v_rang >= public.rang_lecture(m.niveau)));
  IF v_rang >= 1 THEN   -- membres : qui porte le chantier (jamais au public)
    v := v || jsonb_build_object('referent', (SELECT jsonb_build_object('id', p.id, 'nom', p.nom)
                                              FROM public.chantier_membres cm JOIN public.personnes p ON p.id = cm.personne_id
                                              WHERE cm.chantier_id = v_id AND cm.role = 'referent'));
  END IF;
  IF v_rang >= 2 THEN   -- parties prenantes : toute la matière
    v := v || jsonb_build_object(
      'synthese', c.synthese,
      'membres', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', p.id, 'nom', p.nom, 'role', cm.role) ORDER BY cm.role DESC, p.nom), '[]'::jsonb)
                  FROM public.chantier_membres cm JOIN public.personnes p ON p.id = cm.personne_id WHERE cm.chantier_id = v_id),
      'actions', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', a.id, 'titre', a.titre, 'echeance', a.echeance,
                                                               'porteur', a.porteur_id, 'fait', a.fait) ORDER BY a.fait, a.echeance NULLS LAST), '[]'::jsonb)
                  FROM public.chantier_actions a WHERE a.chantier_id = v_id),
      'matiere', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', s.id, 'source', s.source, 'titre', s.titre, 'lien', s.lien,
                                                               'recu_le', s.recu_le) ORDER BY s.recu_le DESC), '[]'::jsonb)
                  FROM public.signaux s WHERE s.chantier_id = v_id));
  END IF;
  IF v_rang >= 3 THEN   -- référent : la file « À publier »
    v := v || jsonb_build_object('a_publier',
      (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', f.id, 'cible', f.cible, 'champ', f.champ, 'niveau', f.niveau,
                                                    'contenu', f.contenu, 'phrase_source', f.phrase_source, 'propose_le', f.propose_le)
                                 ORDER BY f.propose_le), '[]'::jsonb)
       FROM public.file_publication f WHERE f.chantier_id = v_id AND f.statut = 'propose'));
  END IF;
  RETURN v;
END;
$$;

-- Salle d'attente : signaux non rattachés (coordination seule).
CREATE FUNCTION public.salle_attente_signaux(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', s.id, 'source', s.source, 'titre', s.titre, 'contenu', s.contenu,
            'lien', s.lien, 'auteur', s.auteur_id, 'recu_le', s.recu_le, 'suggestion', s.chantier_suggere,
            'suggestion_titre', c.titre, 'confiance', s.confiance, 'proposition', s.proposition) ORDER BY s.recu_le), '[]'::jsonb)
          FROM public.signaux s LEFT JOIN public.chantiers c ON c.id = s.chantier_suggere
          WHERE s.statut = 'en_attente');
END;
$$;

-- Opportunités à saisir : opportunités qualifiées sans référent, visibles des membres (sauf sensibles).
CREATE FUNCTION public.opportunites_a_saisir(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', c.id, 'titre', c.titre, 'partie_publique', c.partie_publique) ORDER BY c.cree_le DESC), '[]'::jsonb)
  FROM public.chantiers c
  WHERE c.type = 'opportunite' AND c.statut = 'qualifie' AND c.niveau_affichage <> 'sensible'
    AND NOT EXISTS (SELECT 1 FROM public.chantier_membres m WHERE m.chantier_id = c.id AND m.role = 'referent')
    AND public.rang_appelant(p_acteur, c.id) >= GREATEST(1, public.rang_lecture(c.niveau_affichage));
$$;

-- ---------------------------------------------------------------------------
-- Captation (étape 1)
-- ---------------------------------------------------------------------------
-- Signal du Pilote (serveur seulement). Rattaché d'office si la confiance dépasse le seuil réglé par PA (vide : jamais),
-- sur un chantier qualifié et non sensible ; sinon, salle d'attente avec la suggestion.
CREATE FUNCTION public.deposer_signal(p_source text, p_titre text, p_contenu text, p_lien text, p_suggere uuid,
                                      p_confiance numeric, p_proposition jsonb DEFAULT NULL,
                                      p_provenance text DEFAULT 'pilote', p_origine_id text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_seuil numeric := (SELECT nullif(valeur, 'null'::jsonb)::text::numeric FROM public.reglages_chantiers WHERE cle = 'seuil_rattachement');
  v_suggere uuid := public.chantier_actuel(p_suggere);
  v_auto boolean;
  v_id uuid;
BEGIN
  IF NOT (auth.uid() IS NULL AND public.rang_appelant(NULL, NULL) = 4) THEN
    RAISE EXCEPTION 'réservé au serveur' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF p_source = 'apport_direct' THEN
    RAISE EXCEPTION 'un apport direct passe par nourrir_pilote' USING ERRCODE = 'check_violation';
  END IF;
  SELECT id INTO v_id FROM public.signaux WHERE provenance = p_provenance AND origine_id = p_origine_id;
  IF v_id IS NOT NULL THEN RETURN v_id; END IF;       -- déjà reçu
  v_auto := v_seuil IS NOT NULL AND p_confiance >= v_seuil AND EXISTS (
    SELECT 1 FROM public.chantiers WHERE id = v_suggere AND statut = 'qualifie' AND niveau_affichage <> 'sensible');
  INSERT INTO public.signaux (source, titre, contenu, lien, chantier_suggere, confiance, proposition, provenance, origine_id,
                              statut, chantier_id, rattache_auto, traite_le)
  VALUES (p_source, left(p_titre, 300), p_contenu, p_lien, v_suggere, p_confiance, p_proposition, p_provenance, p_origine_id,
          CASE WHEN v_auto THEN 'rattache' ELSE 'en_attente' END, CASE WHEN v_auto THEN v_suggere END, v_auto,
          CASE WHEN v_auto THEN now() END)
  RETURNING id INTO v_id;
  PERFORM public.noter(NULL, 'agent', CASE WHEN v_auto THEN 'signal_rattache_auto' ELSE 'signal_en_attente' END,
                       'signal', v_id::text, NULL, jsonb_build_object('suggere', v_suggere, 'confiance', p_confiance));
  RETURN v_id;
END;
$$;

-- « Nourrir le Pilote » : apport signé et horodaté. Sur une fiche : parties prenantes et plus, rattaché à la fiche.
-- En accès général : niveau réseau réglé (reglages_chantiers), va dans la salle d'attente.
CREATE FUNCTION public.nourrir_pilote(p_chantier uuid, p_contenu text, p_lien text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_acteur uuid := public.acteur(p_acteur);
  v_chantier uuid := public.chantier_actuel(p_chantier);
  v_le timestamptz := now();
  v_id uuid;
BEGIN
  IF v_acteur IS NULL THEN
    RAISE EXCEPTION 'apport non signé' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF nullif(trim(p_contenu), '') IS NULL AND nullif(trim(p_lien), '') IS NULL THEN
    RAISE EXCEPTION 'apport vide' USING ERRCODE = 'check_violation';
  END IF;
  IF v_chantier IS NOT NULL THEN
    PERFORM public.exiger_rang_chantier(p_acteur, v_chantier, 2);
    IF (SELECT niveau_affichage FROM public.chantiers WHERE id = v_chantier) = 'sensible'
       AND public.rang_chantier(v_acteur, v_chantier) < 4 THEN
      RAISE EXCEPTION 'chantier sensible' USING ERRCODE = 'insufficient_privilege';
    END IF;
  ELSIF public.niveau_reseau(v_acteur) < (SELECT valeur::text::int FROM public.reglages_chantiers WHERE cle = 'nourrir_general_niveau') THEN
    RAISE EXCEPTION 'apport général non ouvert à ce niveau' USING ERRCODE = 'insufficient_privilege';
  END IF;
  INSERT INTO public.signaux (source, contenu, lien, auteur_id, recu_le, empreinte, statut, chantier_id, chantier_suggere,
                              provenance, traite_le)
  VALUES ('apport_direct', p_contenu, p_lien, v_acteur, v_le,
          encode(sha256(convert_to(v_acteur::text || '|' || v_le::text || '|' || COALESCE(p_contenu, '') || '|' || COALESCE(p_lien, ''), 'UTF8')), 'hex'),
          CASE WHEN v_chantier IS NULL THEN 'en_attente' ELSE 'rattache' END, v_chantier, v_chantier, 'apport',
          CASE WHEN v_chantier IS NULL THEN NULL ELSE v_le END)
  RETURNING id INTO v_id;
  PERFORM public.noter(v_acteur, 'humain', 'nourrir_pilote', 'signal', v_id::text, NULL, jsonb_build_object('chantier', v_chantier));
  RETURN v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- Qualification et désignation (étapes 2 et 3, coordination)
-- ---------------------------------------------------------------------------
-- Rattacher un signal à un chantier existant, ou l'écarter (p_chantier vide).
CREATE FUNCTION public.traiter_signal(p_signal uuid, p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_chantier uuid := public.chantier_actuel(p_chantier);
BEGIN
  UPDATE public.signaux SET statut = CASE WHEN v_chantier IS NULL THEN 'ecarte' ELSE 'rattache' END,
                            chantier_id = v_chantier, traite_par = v_acteur, traite_le = now()
  WHERE id = p_signal;
  IF NOT FOUND THEN RAISE EXCEPTION 'signal inconnu' USING ERRCODE = 'no_data_found'; END IF;
  PERFORM public.noter(v_acteur, 'humain', CASE WHEN v_chantier IS NULL THEN 'signal_ecarte' ELSE 'signal_rattache' END,
                       'signal', p_signal::text, NULL, jsonb_build_object('chantier', v_chantier));
END;
$$;

-- Créer un chantier (depuis un signal ou à la main) : qualifié d'emblée, au niveau « parties prenantes ».
CREATE FUNCTION public.creer_chantier(p_titre text, p_type text, p_signal uuid DEFAULT NULL, p_synthese text DEFAULT NULL,
                                      p_provenance text DEFAULT 'manuel', p_origine_id text DEFAULT NULL,
                                      p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_id uuid;
BEGIN
  INSERT INTO public.chantiers (titre, type, type_confirme, statut, synthese, provenance, origine_id, qualifie_par, qualifie_le, cree_par)
  VALUES (trim(p_titre), p_type, p_type IS NOT NULL, 'qualifie', p_synthese,
          CASE WHEN p_signal IS NOT NULL AND p_provenance = 'manuel' THEN 'signal' ELSE p_provenance END,
          COALESCE(p_origine_id, p_signal::text), v_acteur, now(), v_acteur)
  RETURNING id INTO v_id;
  IF p_signal IS NOT NULL THEN
    PERFORM public.traiter_signal(p_signal, v_id, p_acteur);
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'chantier_cree', 'chantier', v_id::text, NULL, jsonb_build_object('titre', p_titre, 'type', p_type));
  RETURN v_id;
END;
$$;

-- Une quête créée directement dans la guilde devient d'office un chantier (décision de PA du 8/12), sans passer par la
-- salle d'attente ; type à confirmer par la coordination. Idempotent.
CREATE FUNCTION public.chantier_depuis_quete(p_quete uuid, p_titre text, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_id uuid;
BEGIN
  SELECT id INTO v_id FROM public.chantiers WHERE ctg_quest_id = p_quete;
  IF v_id IS NOT NULL THEN RETURN v_id; END IF;
  INSERT INTO public.chantiers (titre, statut, provenance, origine_id, ctg_quest_id, qualifie_le, cree_par)
  VALUES (left(trim(p_titre), 200), 'qualifie', 'ctg', p_quete::text, p_quete, now(), v_acteur)
  RETURNING id INTO v_id;
  PERFORM public.noter(v_acteur, 'agent', 'chantier_depuis_quete', 'chantier', v_id::text, NULL, jsonb_build_object('quete', p_quete));
  RETURN v_id;
END;
$$;

-- Qualifier : type, statut, niveau d'affichage (coordination). Un champ vide n'est pas modifié.
CREATE FUNCTION public.qualifier_chantier(p_chantier uuid, p_type text, p_statut text, p_niveau text,
                                          p_titre text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_avant jsonb;
BEGIN
  SELECT jsonb_build_object('type', type, 'statut', statut, 'niveau', niveau_affichage, 'titre', titre) INTO v_avant
  FROM public.chantiers WHERE id = p_chantier;
  UPDATE public.chantiers SET
    type = COALESCE(p_type, type), type_confirme = type_confirme OR p_type IS NOT NULL,
    statut = COALESCE(p_statut, statut), niveau_affichage = COALESCE(p_niveau, niveau_affichage),
    titre = COALESCE(nullif(trim(p_titre), ''), titre),
    qualifie_par = v_acteur, qualifie_le = COALESCE(qualifie_le, now()),
    clos_le = CASE WHEN p_statut = 'clos' THEN now() WHEN p_statut IS NOT NULL THEN NULL ELSE clos_le END,
    maj_le = now()
  WHERE id = p_chantier;
  IF NOT FOUND THEN RAISE EXCEPTION 'chantier inconnu' USING ERRCODE = 'no_data_found'; END IF;
  PERFORM public.noter(v_acteur, 'humain', 'chantier_qualifie', 'chantier', p_chantier::text, v_avant,
                       jsonb_build_object('type', p_type, 'statut', p_statut, 'niveau', p_niveau, 'titre', p_titre));
END;
$$;

-- Désigner : référent (un seul ; l'ancien redevient partie prenante), partie prenante, ou retrait (p_role vide).
-- Coordination, ou le référent pour les parties prenantes de son chantier.
CREATE FUNCTION public.designer_chantier(p_chantier uuid, p_personne uuid, p_role text, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, p_chantier, CASE WHEN p_role = 'partie_prenante' THEN 3 ELSE 4 END);
BEGIN
  IF p_role IS NULL THEN
    IF public.rang_appelant(p_acteur, p_chantier) < 4
       AND (SELECT role FROM public.chantier_membres WHERE chantier_id = p_chantier AND personne_id = p_personne) = 'referent' THEN
      RAISE EXCEPTION 'seule la coordination change le référent' USING ERRCODE = 'insufficient_privilege';
    END IF;
    DELETE FROM public.chantier_membres WHERE chantier_id = p_chantier AND personne_id = p_personne;
  ELSE
    IF p_role = 'referent' THEN
      UPDATE public.chantier_membres SET role = 'partie_prenante'
      WHERE chantier_id = p_chantier AND role = 'referent' AND personne_id <> p_personne;
    END IF;
    INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_par)
    VALUES (p_chantier, p_personne, p_role, v_acteur)
    ON CONFLICT (chantier_id, personne_id) DO UPDATE SET role = CASE
      WHEN chantier_membres.role = 'referent' AND EXCLUDED.role = 'partie_prenante' THEN 'referent' ELSE EXCLUDED.role END;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'chantier_designation', 'chantier', p_chantier::text, NULL,
                       jsonb_build_object('personne', p_personne, 'role', p_role));
END;
$$;

-- Fusionner : la fiche p_source disparaît dans p_cible (alias gardé, signaux, membres, actions, mises à jour et
-- propositions déplacés). Les champs de la cible restent ; la fusion champ par champ est faite avant, par l'outil de
-- transition (qualifier_chantier, etc.). Refus si les deux ont une quête.
CREATE FUNCTION public.fusionner_chantiers(p_source uuid, p_cible uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        s public.chantiers;
        v_cible_quete uuid;
BEGIN
  IF p_source = p_cible THEN RAISE EXCEPTION 'même chantier' USING ERRCODE = 'check_violation'; END IF;
  SELECT * INTO s FROM public.chantiers WHERE id = p_source;
  SELECT ctg_quest_id INTO v_cible_quete FROM public.chantiers WHERE id = p_cible;
  IF s.id IS NULL OR NOT EXISTS (SELECT 1 FROM public.chantiers WHERE id = p_cible) THEN
    RAISE EXCEPTION 'chantier inconnu' USING ERRCODE = 'no_data_found';
  END IF;
  IF s.ctg_quest_id IS NOT NULL AND v_cible_quete IS NOT NULL THEN
    RAISE EXCEPTION 'les deux chantiers ont une quête' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.signaux SET chantier_id = p_cible WHERE chantier_id = p_source;
  UPDATE public.signaux SET chantier_suggere = p_cible WHERE chantier_suggere = p_source;
  INSERT INTO public.chantier_membres (chantier_id, personne_id, role, ajoute_par, ajoute_le, informe_le)
  SELECT p_cible, personne_id,
         CASE WHEN role = 'referent' AND NOT EXISTS (SELECT 1 FROM public.chantier_membres WHERE chantier_id = p_cible AND role = 'referent')
              THEN 'referent' ELSE 'partie_prenante' END, ajoute_par, ajoute_le, informe_le
  FROM public.chantier_membres WHERE chantier_id = p_source
  ON CONFLICT (chantier_id, personne_id) DO NOTHING;   -- union des parties prenantes
  UPDATE public.chantier_actions SET chantier_id = p_cible WHERE chantier_id = p_source;
  UPDATE public.chantier_mises_a_jour SET chantier_id = p_cible WHERE chantier_id = p_source;
  UPDATE public.file_publication SET chantier_id = p_cible WHERE chantier_id = p_source;
  UPDATE public.chantier_alias SET chantier_id = p_cible WHERE chantier_id = p_source;
  UPDATE public.journal_transition SET chantier_id = p_cible WHERE chantier_id = p_source;
  INSERT INTO public.chantier_alias (ancien_id, chantier_id, provenance, origine_id, titre, fusionne_par)
  VALUES (p_source, p_cible, s.provenance, s.origine_id, s.titre, v_acteur);
  DELETE FROM public.chantiers WHERE id = p_source;
  IF s.ctg_quest_id IS NOT NULL THEN
    UPDATE public.chantiers SET ctg_quest_id = s.ctg_quest_id, maj_le = now() WHERE id = p_cible;
  END IF;
  PERFORM public.noter(v_acteur, 'humain', 'chantier_fusionne', 'chantier', p_cible::text, to_jsonb(s), NULL);
END;
$$;

-- ---------------------------------------------------------------------------
-- Publication (étape 4) et quête (étape 5)
-- ---------------------------------------------------------------------------
-- Proposer : le Pilote (serveur) ou une partie prenante.
CREATE FUNCTION public.proposer_publication(p_chantier uuid, p_cible text, p_contenu text, p_champ text DEFAULT NULL,
                                            p_niveau text DEFAULT NULL, p_phrase_source text DEFAULT NULL,
                                            p_signal uuid DEFAULT NULL, p_quete_vue_le text DEFAULT NULL,
                                            p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, public.chantier_actuel(p_chantier), 2);
        v_id uuid;
BEGIN
  IF p_cible = 'ctg_champ' AND (SELECT ctg_quest_id FROM public.chantiers WHERE id = public.chantier_actuel(p_chantier)) IS NULL THEN
    RAISE EXCEPTION 'ce chantier n''a pas de quête' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO public.file_publication (chantier_id, cible, champ, niveau, contenu, phrase_source, signal_id, quete_vue_le, propose_par)
  VALUES (public.chantier_actuel(p_chantier), p_cible, p_champ,
          CASE WHEN p_cible = 'mise_a_jour' THEN COALESCE(p_niveau, 'parties_prenantes') END,
          p_contenu, p_phrase_source, p_signal, p_quete_vue_le, v_acteur)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- Décider : le référent (ou la coordination) valide, éventuellement avec un texte modifié, ou écarte.
-- Fiche (synthèse, partie publique, mise à jour) : appliqué tout de suite. Champ de quête : le site compare d'abord
-- la version de la quête lue maintenant (p_quete_maintenant) à celle de la proposition ; si elle a changé, la
-- proposition est périmée ; sinon elle est validée, puis écrite dans la quête au nom du référent (ecrit).
CREATE FUNCTION public.decider_publication(p_id uuid, p_valider boolean, p_texte text DEFAULT NULL,
                                           p_quete_maintenant text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE f public.file_publication;
        v_acteur uuid;
        v_texte text;
        v_statut text;
BEGIN
  SELECT * INTO f FROM public.file_publication WHERE id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'proposition inconnue' USING ERRCODE = 'no_data_found'; END IF;
  v_acteur := public.exiger_rang_chantier(p_acteur, f.chantier_id, 3);
  IF f.statut <> 'propose' THEN RETURN f.statut; END IF;
  v_texte := COALESCE(nullif(trim(p_texte), ''), f.contenu);
  v_statut := CASE
    WHEN NOT p_valider THEN 'ecarte'
    WHEN f.cible = 'ctg_champ' AND f.quete_vue_le IS DISTINCT FROM p_quete_maintenant THEN 'perime'
    ELSE 'valide' END;
  IF v_statut = 'valide' AND f.cible = 'synthese' THEN
    UPDATE public.chantiers SET synthese = v_texte, maj_le = now() WHERE id = f.chantier_id;
  ELSIF v_statut = 'valide' AND f.cible = 'partie_publique' THEN
    UPDATE public.chantiers SET partie_publique = v_texte, maj_le = now() WHERE id = f.chantier_id;
  ELSIF v_statut = 'valide' AND f.cible = 'mise_a_jour' THEN
    INSERT INTO public.chantier_mises_a_jour (chantier_id, texte, niveau, signal_id, publie_par)
    VALUES (f.chantier_id, v_texte, f.niveau, f.signal_id, v_acteur);
  END IF;
  UPDATE public.file_publication SET statut = v_statut, texte_final = v_texte, decide_par = v_acteur, decide_le = now()
  WHERE id = p_id;
  PERFORM public.noter(v_acteur, 'humain', 'publication_' || v_statut, 'chantier', f.chantier_id::text, NULL,
                       jsonb_build_object('proposition', p_id, 'cible', f.cible, 'champ', f.champ));
  RETURN v_statut;
END;
$$;

-- Le site a écrit le champ dans la quête (par le MCP, au nom du référent) : la proposition est close.
CREATE FUNCTION public.noter_publication_ecrite(p_id uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_chantier uuid := (SELECT chantier_id FROM public.file_publication WHERE id = p_id);
BEGIN
  PERFORM public.exiger_rang_chantier(p_acteur, v_chantier, 3);
  UPDATE public.file_publication SET statut = 'ecrit' WHERE id = p_id AND statut = 'valide' AND cible = 'ctg_champ';
END;
$$;

-- Peut-on activer une quête ? Chantier qualifié seulement ; le référent ou la coordination ; un chantier sensible
-- n'a jamais de quête publique : la coordination seule décide alors (quête réservée à l'équipe, ou rien).
CREATE FUNCTION public.peut_activer_quete(p_chantier uuid, p_acteur uuid DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.statut = 'qualifie' AND c.ctg_quest_id IS NULL AND c.type_confirme
     AND public.rang_appelant(p_acteur, c.id) >= CASE WHEN c.niveau_affichage = 'sensible' THEN 4 ELSE 3 END
  FROM public.chantiers c WHERE c.id = p_chantier;
$$;

-- Enregistrer l'identifiant de la quête créée par le MCP (activation), ou reliée par la coordination (transition).
CREATE FUNCTION public.enregistrer_quete_chantier(p_chantier uuid, p_quete uuid, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.acteur(p_acteur);
BEGIN
  IF NOT public.peut_activer_quete(p_chantier, p_acteur) AND public.rang_appelant(p_acteur, p_chantier) < 4 THEN
    RAISE EXCEPTION 'activation non permise (chantier non qualifié, ou réservée à la coordination)' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF EXISTS (SELECT 1 FROM public.chantiers WHERE ctg_quest_id = p_quete AND id <> p_chantier) THEN
    RAISE EXCEPTION 'cette quête est déjà reliée à un autre chantier' USING ERRCODE = 'check_violation';
  END IF;
  UPDATE public.chantiers SET ctg_quest_id = p_quete, maj_le = now() WHERE id = p_chantier;
  PERFORM public.noter(v_acteur, 'humain', 'quete_activee', 'chantier', p_chantier::text, NULL, jsonb_build_object('quete', p_quete));
END;
$$;

-- Prochaines actions (avant la quête) : le référent et la coordination les écrivent ; les parties prenantes les lisent.
CREATE FUNCTION public.ecrire_action(p_chantier uuid, p_titre text, p_echeance date DEFAULT NULL, p_porteur uuid DEFAULT NULL,
                                     p_fait boolean DEFAULT false, p_id uuid DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_rang_chantier(p_acteur, p_chantier, 3);
        v_id uuid := p_id;
BEGIN
  IF v_id IS NULL THEN
    INSERT INTO public.chantier_actions (chantier_id, titre, echeance, porteur_id, fait, cree_par)
    VALUES (p_chantier, trim(p_titre), p_echeance, p_porteur, p_fait, v_acteur) RETURNING id INTO v_id;
  ELSE
    UPDATE public.chantier_actions SET titre = COALESCE(nullif(trim(p_titre), ''), titre), echeance = p_echeance,
      porteur_id = p_porteur, fait = p_fait WHERE id = v_id AND chantier_id = p_chantier;
  END IF;
  RETURN v_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- Journal des décisions de transition (le pont, lancement une seule fois)
-- ---------------------------------------------------------------------------
CREATE FUNCTION public.noter_transition(p_lot text, p_action text, p_a_blanc boolean, p_sources jsonb, p_chantier uuid,
                                        p_champs jsonb DEFAULT NULL, p_avant jsonb DEFAULT NULL, p_apres jsonb DEFAULT NULL,
                                        p_acteur uuid DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
        v_id bigint;
BEGIN
  INSERT INTO public.journal_transition (lot, action, a_blanc, sources, chantier_id, champs, avant, apres, par)
  VALUES (p_lot, p_action, p_a_blanc, COALESCE(p_sources, '{}'::jsonb), p_chantier, p_champs, p_avant, p_apres, v_acteur)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

CREATE FUNCTION public.journal_lot(p_lot text, p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(j) ORDER BY j.id), '[]'::jsonb) FROM public.journal_transition j WHERE j.lot = p_lot);
END;
$$;

-- Droits : aucune table en direct ; fonctions de lecture et d'action ouvertes aux personnes connectées et au serveur
-- (chacune vérifie le rang) ; dépôt des signaux du Pilote : serveur seul.
REVOKE ALL ON public.chantiers, public.chantier_alias, public.chantier_membres, public.signaux, public.chantier_mises_a_jour,
  public.chantier_actions, public.file_publication, public.journal_transition, public.reglages_chantiers FROM anon, authenticated;
REVOKE ALL ON FUNCTION public.rang_chantier(uuid, uuid), public.rang_appelant(uuid, uuid), public.exiger_rang_chantier(uuid, uuid, int),
  public.deposer_signal(text, text, text, text, uuid, numeric, jsonb, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deposer_signal(text, text, text, text, uuid, numeric, jsonb, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION
  public.fiche_chantier(uuid, uuid), public.salle_attente_signaux(uuid), public.opportunites_a_saisir(uuid),
  public.nourrir_pilote(uuid, text, text, uuid), public.traiter_signal(uuid, uuid, uuid),
  public.creer_chantier(text, text, uuid, text, text, text, uuid), public.chantier_depuis_quete(uuid, text, uuid),
  public.qualifier_chantier(uuid, text, text, text, text, uuid), public.designer_chantier(uuid, uuid, text, uuid),
  public.fusionner_chantiers(uuid, uuid, uuid), public.proposer_publication(uuid, text, text, text, text, text, uuid, text, uuid),
  public.decider_publication(uuid, boolean, text, text, uuid), public.noter_publication_ecrite(uuid, uuid),
  public.peut_activer_quete(uuid, uuid), public.enregistrer_quete_chantier(uuid, uuid, uuid),
  public.ecrire_action(uuid, text, date, uuid, boolean, uuid, uuid),
  public.noter_transition(text, text, boolean, jsonb, uuid, jsonb, jsonb, jsonb, uuid), public.journal_lot(text, uuid)
  TO authenticated, service_role;
