-- Base Trois-Tiers — besoins des projets dans « À soutenir » (décisions de PA du 15/12/2026 : 1B, 2A).
--
-- La page publique « À soutenir » a deux parties : les lieux, et les projets et groupes de travail. Pour un projet :
--   * avant ChangeTheGame : les besoins ouverts que le ou la référent·e a rendus publics (case « public » du besoin), et
--     seulement si le gradient laisse voir les besoins du projet au public (forme_visible 'besoins' au niveau 0 : jamais un
--     projet sensible ; « les besoins peuvent circuler publiquement » réglé sur le projet, ou matrice qui l'autorise) ;
--   * une fois le projet devenu quête : rien de la base (les besoins y ont été versés), le site lit les besoins publics de la
--     quête chez ChangeTheGame (la base ne rend que l'identifiant de la quête). Quête suspendue ou archivée : rien.
-- Seuls les projets qualifiés par la coordination (chantier « qualifié ») ; jamais un champ de la salle d'attente.
-- Le titre n'est rendu que s'il est visible du public ; sinon le site dit « un projet de Trois-Tiers » et son type.
-- Rien n'est copié : lecture seule, au moment de l'affichage.

CREATE OR REPLACE FUNCTION public.projets_a_soutenir()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(jsonb_agg(x ORDER BY x->>'tri'), '[]'::jsonb) FROM (
    SELECT jsonb_build_object(
      'id', p.id,
      'titre', CASE WHEN public.forme_visible(p, 'titre', 0) IS NOT NULL AND NOT p.en_proposition THEN p.titre END,
      'resume', CASE WHEN public.forme_visible(p, 'titre', 0) IS NOT NULL AND NOT p.en_proposition AND p.resume_valide
                     THEN p.resume_public END,
      'type', c.type,
      'quete', CASE WHEN c.quete_veto IS NULL THEN COALESCE(c.ctg_quest_id, p.ctg_quete_id) END,
      'besoins', CASE WHEN COALESCE(c.ctg_quest_id, p.ctg_quete_id) IS NOT NULL THEN '[]'::jsonb ELSE
        (SELECT COALESCE(jsonb_agg(jsonb_build_object('titre', b.titre, 'description', b.description, 'categorie', b.categorie)
                                   ORDER BY b.cree_le), '[]'::jsonb)
         FROM public.besoins_projet b WHERE b.projet_id = p.id AND NOT b.supprime AND b.public AND b.statut = 'OPEN') END,
      'tri', lower(COALESCE(p.titre, ''))) x
    FROM public.projets p
    JOIN LATERAL (SELECT ch.* FROM public.chantiers ch WHERE ch.projet_id = p.id AND ch.statut = 'qualifie'
                  ORDER BY ch.cree_le DESC LIMIT 1) c ON true
    WHERE public.forme_visible(p, 'besoins', 0) IS NOT NULL
      AND p.etape NOT IN ('clos', 'abandonne')
  ) s
  WHERE x->>'quete' IS NOT NULL OR jsonb_array_length(x->'besoins') > 0;
$$;

REVOKE ALL ON FUNCTION public.projets_a_soutenir() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.projets_a_soutenir() TO anon, authenticated, service_role;
