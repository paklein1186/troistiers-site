-- Base Trois-Tiers — traduction des brouillons en français (décision de PA du 4/12, option C « perpétuelle »).
--
-- Des résumés et enjeux arrivent en anglais (quêtes nées sur ChangeTheGame, reprises telles quelles). Une tâche planifiée
-- du compte de PA (une session Claude, plusieurs fois par jour) lit les brouillons qu'elle n'a pas encore vus, traduit en
-- français ceux qui ne le sont pas, et les réécrit **en brouillon** : la validation reste humaine (page Brouillons).
-- Le site n'appelle toujours aucun modèle (décision du 4/12, option A) ; seuls ces brouillons sont lus.
--
-- Accès : pas la clé serveur. La tâche n'a que la clé publique de la base et une clé de service propre, envoyée dans
-- l'en-tête x-traduction-key ; la base n'en garde que l'empreinte (sha256). Deux fonctions seulement l'acceptent.
-- Le titre n'est pas traduit (il suit la quête de ChangeTheGame).

CREATE TABLE public.cles_service (
  nom text PRIMARY KEY,
  empreinte text NOT NULL,
  creee_le timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.cles_service ENABLE ROW LEVEL SECURITY;   -- aucune règle : illisible hors fonctions
REVOKE ALL ON public.cles_service FROM PUBLIC, anon, authenticated;

-- Empreinte du texte vu par la tâche : un brouillon modifié depuis (par une personne ou un import) est relu.
ALTER TABLE public.projets ADD COLUMN brouillon_langue_vue text;

CREATE FUNCTION public.empreinte_brouillon(p public.projets) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT md5(coalesce(CASE WHEN p.resume_valide THEN '' ELSE p.resume_public END, '') || E'\x1f'
             || coalesce(CASE WHEN p.enjeux_valide THEN '' ELSE p.enjeux END, ''));
$$;

-- À lancer par PA dans le SQL Editor : crée (ou remplace) la clé et l'affiche une seule fois.
CREATE FUNCTION public.creer_cle_service(p_nom text) RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_cle text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
BEGIN
  INSERT INTO public.cles_service (nom, empreinte) VALUES (p_nom, encode(sha256(convert_to(v_cle, 'UTF8')), 'hex'))
  ON CONFLICT (nom) DO UPDATE SET empreinte = excluded.empreinte, creee_le = now();
  RETURN v_cle;
END;
$$;
REVOKE ALL ON FUNCTION public.creer_cle_service(text) FROM PUBLIC, anon, authenticated;

-- La clé de l'appel (en-tête HTTP, ou réglage de session pour les tests) correspond-elle à la clé « nom » ?
CREATE FUNCTION public.cle_service_valide(p_nom text) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cles_service c,
      LATERAL (SELECT nullif(coalesce(
        nullif(current_setting('request.headers', true), '')::json ->> 'x-traduction-key',
        current_setting('test.cle_service', true)), '') AS cle) a
    WHERE c.nom = p_nom AND a.cle IS NOT NULL AND length(a.cle) >= 32
      AND c.empreinte = encode(sha256(convert_to(a.cle, 'UTF8')), 'hex'));
$$;
REVOKE ALL ON FUNCTION public.cle_service_valide(text) FROM PUBLIC, anon, authenticated;

-- Brouillons pas encore vus (50 au plus) : seulement le texte non validé.
CREATE FUNCTION public.brouillons_a_traduire() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.cle_service_valide('traduction') THEN
    RAISE EXCEPTION 'clé de traduction refusée' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'id', p.id, 'titre', p.titre, 'empreinte', public.empreinte_brouillon(p),
            'resume', CASE WHEN p.resume_valide THEN NULL ELSE p.resume_public END,
            'enjeux', CASE WHEN p.enjeux_valide THEN NULL ELSE p.enjeux END)), '[]'::jsonb)
          FROM (SELECT * FROM public.projets p
                WHERE ((p.resume_public IS NOT NULL AND NOT p.resume_valide) OR (p.enjeux IS NOT NULL AND NOT p.enjeux_valide))
                  AND public.empreinte_brouillon(p) IS DISTINCT FROM p.brouillon_langue_vue
                ORDER BY p.id LIMIT 50) p);
END;
$$;

-- Réécrit un brouillon traduit (null = déjà en français, on garde le texte) et le marque vu. Si le texte a changé depuis
-- la lecture, ou a été validé entre-temps, rien n'est écrit : renvoie 'change' et il sera relu au tour suivant.
CREATE FUNCTION public.traduire_brouillon(p_projet uuid, p_empreinte text, p_resume text DEFAULT NULL, p_enjeux text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  pr public.projets;
BEGIN
  IF NOT public.cle_service_valide('traduction') THEN
    RAISE EXCEPTION 'clé de traduction refusée' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT * INTO pr FROM public.projets WHERE id = p_projet FOR UPDATE;
  IF NOT FOUND THEN RETURN 'introuvable'; END IF;
  IF public.empreinte_brouillon(pr) IS DISTINCT FROM p_empreinte THEN RETURN 'change'; END IF;
  UPDATE public.projets SET
    resume_public = CASE WHEN NOT resume_valide AND resume_public IS NOT NULL AND nullif(trim(p_resume), '') IS NOT NULL
                         THEN left(trim(p_resume), 600) ELSE resume_public END,
    enjeux = CASE WHEN NOT enjeux_valide AND enjeux IS NOT NULL AND nullif(trim(p_enjeux), '') IS NOT NULL
                  THEN left(trim(p_enjeux), 1200) ELSE enjeux END
  WHERE id = p_projet RETURNING * INTO pr;
  UPDATE public.projets SET brouillon_langue_vue = public.empreinte_brouillon(pr) WHERE id = p_projet;
  RETURN CASE WHEN nullif(trim(p_resume), '') IS NULL AND nullif(trim(p_enjeux), '') IS NULL THEN 'vu' ELSE 'traduit' END;
END;
$$;

REVOKE ALL ON FUNCTION public.brouillons_a_traduire() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.traduire_brouillon(uuid, text, text, text) FROM PUBLIC;
-- Appelées avec la clé publique (rôle anon) : la clé de traduction fait la vérification.
GRANT EXECUTE ON FUNCTION public.brouillons_a_traduire() TO anon, service_role;
GRANT EXECUTE ON FUNCTION public.traduire_brouillon(uuid, text, text, text) TO anon, service_role;
