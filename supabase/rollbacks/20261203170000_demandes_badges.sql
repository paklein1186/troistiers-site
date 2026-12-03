-- Retour en arrière de 20261203170000_demandes_badges.sql. Les demandes déjà reçues deviennent des messages « contact »
-- (rien n'est effacé ; leur nature est gardée dans champs.demande_origine).
UPDATE public.messages_site SET champs = champs || jsonb_build_object('demande_origine', type), type = 'contact'
WHERE type IN ('carte_accompagnant', 'effectif');
ALTER TABLE public.messages_site DROP CONSTRAINT IF EXISTS messages_site_type_check;
ALTER TABLE public.messages_site ADD CONSTRAINT messages_site_type_check
  CHECK (type IN ('contact', 'evenement', 'tiers_a_tiers', 'ressource'));
