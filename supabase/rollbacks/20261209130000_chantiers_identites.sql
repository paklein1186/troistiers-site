-- Retour en arrière de 20261209130000_chantiers_identites.sql (rapprochement des identités).
-- Les liens « sans fiche » déjà passés en GUILD ou COMPANY restent tels quels.
DROP TRIGGER IF EXISTS personnes_relier_alias ON public.personnes;
DROP FUNCTION IF EXISTS public.relier_alias_en_attente();
DROP FUNCTION IF EXISTS public.compte_ctg_du_code(text, text);
DROP FUNCTION IF EXISTS public.trancher_identite_entite(text, text, text, text, boolean, text, uuid);
DROP FUNCTION IF EXISTS public.trancher_identite_personne(text, text, uuid, text, boolean, text, uuid);
DROP FUNCTION IF EXISTS public.proposer_identites(jsonb, jsonb, uuid);
DROP FUNCTION IF EXISTS public.identites_a_rapprocher(uuid);
DROP FUNCTION IF EXISTS public.recenser_entites();
DROP FUNCTION IF EXISTS public.cle_entite(text);
DROP TABLE IF EXISTS public.alias_entites;
ALTER TABLE public.alias_personnes
  DROP COLUMN IF EXISTS ctg_user_id, DROP COLUMN IF EXISTS ctg_nom, DROP COLUMN IF EXISTS statut,
  DROP COLUMN IF EXISTS candidats, DROP COLUMN IF EXISTS propose_le, DROP COLUMN IF EXISTS decide_par,
  DROP COLUMN IF EXISTS decide_le, DROP COLUMN IF EXISTS motif;
