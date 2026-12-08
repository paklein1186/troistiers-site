-- Retour en arrière : plus d'équipe de projet reliée aux badges, plus de fiche créée à la qualification, plus de type « socle ».
-- Les projets, fiches et badges déjà créés restent (rien n'est effacé) ; proposer_champ et rattacher_champ gardent
-- leur version de cette migration (ils fonctionnent sans elle, la liste des types exceptée).
DROP TRIGGER IF EXISTS chantier_membres_badges ON public.chantier_membres;
DROP TRIGGER IF EXISTS chantiers_fiche ON public.chantiers;
DROP FUNCTION IF EXISTS public.projets_membre(uuid, boolean);
DROP FUNCTION IF EXISTS public.designer_equipe_projet(uuid, uuid, text, uuid);
DROP FUNCTION IF EXISTS public.regler_type_projet(uuid, text, uuid);
DROP FUNCTION IF EXISTS public.equipe_projet(uuid, uuid);
DROP FUNCTION IF EXISTS public.chantier_du_projet(uuid);
DROP FUNCTION IF EXISTS public.chantier_vers_projet();
DROP FUNCTION IF EXISTS public.equipe_vers_badges();
DROP FUNCTION IF EXISTS public.equiper_membre_projet(uuid, uuid, text, uuid);
UPDATE public.chantiers SET type = 'mission_interne' WHERE type = 'socle';
ALTER TABLE public.chantiers DROP CONSTRAINT IF EXISTS chantiers_type_check;
ALTER TABLE public.chantiers ADD CONSTRAINT chantiers_type_check
  CHECK (type IN ('gt', 'mission_interne', 'mission_accompagnants', 'piste', 'opportunite'));
CREATE OR REPLACE FUNCTION public.types_projet()
RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT ARRAY['gt', 'mission_interne', 'mission_accompagnants', 'piste', 'opportunite'];
$$;
CREATE OR REPLACE FUNCTION public.type_depuis_famille(p_famille text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN p_famille IS NULL THEN NULL
    WHEN p_famille = 'gt-pistes' THEN 'piste'
    WHEN p_famille LIKE 'gt-%' THEN 'gt'
    WHEN p_famille LIKE 'socle-%' THEN 'mission_interne'
    WHEN p_famille LIKE 'coordination-%' THEN 'mission_accompagnants'
  END;
$$;
