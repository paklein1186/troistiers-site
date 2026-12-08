-- Retour en arrière de 20261209190000_propositions_membres.sql (les propositions déjà reçues restent dans la salle).
DROP TRIGGER IF EXISTS chantiers_proposant ON public.chantiers;
DROP FUNCTION IF EXISTS public.proposant_partie_prenante();
DROP FUNCTION IF EXISTS public.mes_propositions(uuid);
DROP FUNCTION IF EXISTS public.proposer_champ(text, text, text, text, uuid);
-- rattacher_champ garde sa nouvelle version (compatible : elle relie en plus la mission du Pilote au projet).
