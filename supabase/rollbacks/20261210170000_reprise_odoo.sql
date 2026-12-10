-- Retour en arrière de 20261210170000_reprise_odoo.sql. La liste Odoo est effacée (elle se recharge avec
-- scripts/importer-cotisations-odoo.mjs) ; les demandes reçues deviennent des messages « contact » (rien n'est perdu).
DROP FUNCTION IF EXISTS public.marquer_cotisation_reprise(text, uuid, boolean, uuid);
DROP FUNCTION IF EXISTS public.cotisations_odoo_liste(uuid);
DROP TABLE IF EXISTS public.cotisations_odoo;
UPDATE public.messages_site SET champs = champs || jsonb_build_object('demande_origine', type), type = 'contact'
WHERE type = 'reprise_odoo';
ALTER TABLE public.messages_site DROP CONSTRAINT IF EXISTS messages_site_type_check;
ALTER TABLE public.messages_site ADD CONSTRAINT messages_site_type_check
  CHECK (type IN ('contact', 'evenement', 'tiers_a_tiers', 'ressource', 'carte_accompagnant', 'effectif'));
