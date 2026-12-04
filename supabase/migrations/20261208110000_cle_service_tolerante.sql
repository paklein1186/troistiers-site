-- Base Trois-Tiers — clé de traduction : lecture tolérante et diagnostic (4/12).
-- Le secret réseau peut arriver avec « Bearer », des guillemets ou des espaces selon la façon dont il a été saisi.
-- cle_recue() nettoie la valeur ; diagnostic_cle_service() dit seulement la forme reçue, jamais la clé.

CREATE OR REPLACE FUNCTION public.cle_recue() RETURNS text LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT nullif(btrim(regexp_replace(btrim(coalesce(
    nullif(current_setting('request.headers', true), '')::json ->> 'x-traduction-key',
    current_setting('test.cle_service', true), '')), '^(bearer|token|key)\s+', '', 'i'), E' \t\r\n"'''), '');
$$;
REVOKE ALL ON FUNCTION public.cle_recue() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.cle_service_valide(p_nom text) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cles_service c, LATERAL (SELECT public.cle_recue() AS cle) a
    WHERE c.nom = p_nom AND a.cle IS NOT NULL AND length(a.cle) >= 32
      AND c.empreinte = encode(sha256(convert_to(a.cle, 'UTF8')), 'hex'));
$$;

-- Forme de ce qui est reçu (pour comprendre un refus), sans rien révéler de la clé.
CREATE FUNCTION public.diagnostic_cle_service() RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH brut AS (SELECT coalesce(nullif(current_setting('request.headers', true), '')::json ->> 'x-traduction-key',
                                current_setting('test.cle_service', true), '') AS v)
  SELECT jsonb_build_object(
    'recue', length(v) > 0,
    'longueur_brute', length(v),
    'longueur_nettoyee', coalesce(length(public.cle_recue()), 0),
    'commence_par_bearer', v ~* '^\s*bearer\s',
    'valeur_bidon', v = 'remplace-par-le-proxy',
    'cle_creee', EXISTS (SELECT 1 FROM public.cles_service WHERE nom = 'traduction'),
    'correspond', public.cle_service_valide('traduction'))
  FROM brut;
$$;
REVOKE ALL ON FUNCTION public.diagnostic_cle_service() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.diagnostic_cle_service() TO anon, service_role;
