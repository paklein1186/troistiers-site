-- Demandes de badge (Handbook du 3/12, point 6 de l'audit) : « Demander la carte Accompagnant » (validée par le lead du
-- bureau AMO) et « Demander à devenir effectif » (actée en assemblée générale). Elles arrivent dans la boîte de la
-- coordination (/membre/coordination/messages) comme les autres formulaires ; le badge lui-même s'accorde sur ChangeTheGame.
-- Retour en arrière : supabase/rollbacks/20261203170000_demandes_badges.sql.
ALTER TABLE public.messages_site DROP CONSTRAINT IF EXISTS messages_site_type_check;
ALTER TABLE public.messages_site ADD CONSTRAINT messages_site_type_check
  CHECK (type IN ('contact', 'evenement', 'tiers_a_tiers', 'ressource', 'carte_accompagnant', 'effectif'));
