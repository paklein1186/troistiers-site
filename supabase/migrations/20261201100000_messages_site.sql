-- Formulaires de partage du site (étape 6 de l'audit du 1er décembre 2026, décision de PA) : contact et premier appel,
-- proposer un événement, proposer un Tiers à Tiers, partager une ressource. Les messages arrivent dans une boîte de
-- la coordination (/membre/coordination/messages). La lettre d'information et les inscriptions aux événements restent
-- sur Odoo pour l'instant.
--
-- Seul le serveur du site dépose un message (clé serveur) ; seule la coordination (niveau 5) les lit et les traite.
-- Les coordonnées (nom, e-mail, téléphone) ne servent qu'à répondre ; un message peut être effacé définitivement.

CREATE TABLE public.messages_site (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type text NOT NULL CHECK (type IN ('contact', 'evenement', 'tiers_a_tiers', 'ressource')),
  nom text NOT NULL CHECK (length(nom) BETWEEN 1 AND 200),
  email text NOT NULL CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' AND length(email) <= 254),
  champs jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(champs) = 'object' AND length(champs::text) <= 20000),
  personne_id uuid REFERENCES public.personnes(id) ON DELETE SET NULL,
  statut text NOT NULL DEFAULT 'nouveau' CHECK (statut IN ('nouveau', 'en_cours', 'traite', 'ecarte')),
  note text CHECK (length(note) <= 2000),
  cree_le timestamptz NOT NULL DEFAULT now(),
  traite_par uuid REFERENCES public.personnes(id) ON DELETE SET NULL,
  traite_le timestamptz
);
CREATE INDEX messages_site_statut ON public.messages_site (statut, cree_le DESC);
ALTER TABLE public.messages_site ENABLE ROW LEVEL SECURITY;
-- Aucune politique : la table ne se lit et ne s'écrit que par les fonctions ci-dessous.

-- Déposer un message (serveur du site uniquement). p_acteur : la personne connectée, si elle l'est.
CREATE FUNCTION public.deposer_message(p_type text, p_nom text, p_email text, p_champs jsonb, p_acteur uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid;
BEGIN
  IF NOT public.appel_serveur() THEN
    RAISE EXCEPTION 'réservé au serveur du site' USING ERRCODE = 'insufficient_privilege';
  END IF;
  INSERT INTO public.messages_site (type, nom, email, champs, personne_id)
  VALUES (p_type, btrim(p_nom), lower(btrim(p_email)), COALESCE(p_champs, '{}'::jsonb),
          (SELECT id FROM public.personnes WHERE id = p_acteur))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- Boîte de la coordination : messages d'un statut (ou tous les ouverts : nouveau + en cours).
CREATE FUNCTION public.messages_site_liste(p_acteur uuid DEFAULT NULL, p_statut text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'id', m.id, 'type', m.type, 'nom', m.nom, 'email', m.email, 'champs', m.champs,
            'membre', m.personne_id IS NOT NULL, 'statut', m.statut, 'note', m.note, 'cree_le', m.cree_le,
            'traite_le', m.traite_le, 'traite_par', pt.nom) ORDER BY m.cree_le DESC), '[]'::jsonb)
          FROM public.messages_site m LEFT JOIN public.personnes pt ON pt.id = m.traite_par
          WHERE CASE WHEN p_statut IS NULL THEN m.statut IN ('nouveau', 'en_cours') ELSE m.statut = p_statut END);
END;
$$;

-- Changer le statut d'un message (avec une note interne facultative), ou l'effacer définitivement.
CREATE FUNCTION public.traiter_message(p_id uuid, p_statut text, p_note text DEFAULT NULL, p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_acteur uuid := public.exiger_coordination(p_acteur);
BEGIN
  IF p_statut = 'efface' THEN
    DELETE FROM public.messages_site WHERE id = p_id;
  ELSE
    UPDATE public.messages_site
       SET statut = p_statut, note = COALESCE(p_note, note),
           traite_par = CASE WHEN p_statut = 'nouveau' THEN NULL ELSE (SELECT id FROM public.personnes WHERE id = v_acteur) END,
           traite_le = CASE WHEN p_statut = 'nouveau' THEN NULL ELSE now() END
     WHERE id = p_id;
  END IF;
  IF NOT FOUND THEN RAISE EXCEPTION 'message introuvable'; END IF;
END;
$$;

CREATE FUNCTION public.nb_messages_nouveaux(p_acteur uuid DEFAULT NULL)
RETURNS int LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN public.niveau_reseau(public.acteur(p_acteur)) >= 5
    THEN (SELECT count(*)::int FROM public.messages_site WHERE statut = 'nouveau') ELSE 0 END;
$$;

REVOKE ALL ON FUNCTION public.deposer_message(text, text, text, jsonb, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deposer_message(text, text, text, jsonb, uuid) TO service_role;
REVOKE ALL ON FUNCTION public.messages_site_liste(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.traiter_message(uuid, text, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.nb_messages_nouveaux(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.messages_site_liste(uuid, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.traiter_message(uuid, text, text, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.nb_messages_nouveaux(uuid) TO authenticated, service_role;
