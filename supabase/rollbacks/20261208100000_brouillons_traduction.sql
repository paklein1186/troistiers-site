-- Retour en arrière de 20261208100000_brouillons_traduction.sql (les traductions déjà écrites restent).
DROP FUNCTION IF EXISTS public.traduire_brouillon(uuid, text, text, text);
DROP FUNCTION IF EXISTS public.brouillons_a_traduire();
DROP FUNCTION IF EXISTS public.cle_service_valide(text);
DROP FUNCTION IF EXISTS public.creer_cle_service(text);
DROP FUNCTION IF EXISTS public.empreinte_brouillon(public.projets);
ALTER TABLE public.projets DROP COLUMN IF EXISTS brouillon_langue_vue;
DROP TABLE IF EXISTS public.cles_service;
DROP FUNCTION IF EXISTS public.diagnostic_cle_service();
DROP FUNCTION IF EXISTS public.cle_recue();
