-- Retour en arrière : titre « Accompagnement · <lieu> · <enjeu> » du 28/11.
CREATE OR REPLACE FUNCTION public.titre_quete(pr public.projets)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE WHEN public.type_quete_de(pr) = 'accompagnement'
              THEN left('Accompagnement · ' || COALESCE(public.lieu_de(pr), pr.territoire, pr.titre)
                        || COALESCE(' · ' || nullif(trim(pr.enjeu_court), ''), ''), 200)
              ELSE pr.titre END;
$$;
REVOKE ALL ON FUNCTION public.titre_quete(public.projets) FROM PUBLIC, anon, authenticated;
