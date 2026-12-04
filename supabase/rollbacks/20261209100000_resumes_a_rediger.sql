-- Retour en arrière de 20261209100000_resumes_a_rediger.sql (les brouillons déjà écrits restent).
DROP FUNCTION IF EXISTS public.rediger_resume(uuid, text, text);
DROP FUNCTION IF EXISTS public.resumes_a_rediger();
ALTER TABLE public.projets DROP COLUMN IF EXISTS resume_auto_le;
