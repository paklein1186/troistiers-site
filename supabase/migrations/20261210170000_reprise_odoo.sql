-- Reprise des cotisations payées sur l'ancien système (Odoo), option C de PA du 10/12/2026.
-- Une personne connectée déclare « J'ai déjà cotisé sur l'ancien système » (pour elle ou pour une structure) ; la demande
-- arrive dans la boîte de la coordination (/membre/coordination/messages) avec les lignes Odoo qui lui ressemblent.
-- La coordination valide, puis donne l'adhésion ou les sièges sur ChangeTheGame (source de vérité) : la base ne crée rien.
-- La liste Odoo (cotisations_odoo) est chargée par scripts/importer-cotisations-odoo.mjs, jamais versée dans le dépôt ;
-- elle n'est lisible que par la coordination, au travers de cotisations_odoo_liste.
-- Retour en arrière : supabase/rollbacks/20261210170000_reprise_odoo.sql.
ALTER TABLE public.messages_site DROP CONSTRAINT IF EXISTS messages_site_type_check;
ALTER TABLE public.messages_site ADD CONSTRAINT messages_site_type_check
  CHECK (type IN ('contact', 'evenement', 'tiers_a_tiers', 'ressource', 'carte_accompagnant', 'effectif', 'reprise_odoo'));

CREATE TABLE public.cotisations_odoo (
  reference text PRIMARY KEY,                -- référence de commande Odoo
  client text NOT NULL,                      -- tel qu'Odoo l'écrit (« Structure, personne » ou « Personne »)
  montant numeric,                           -- récurrent total
  plan text,                                 -- « Annuel », « Mensuel », « Annuel (2 personnes) »…
  statut text,                               -- statut d'abonnement Odoo
  debut date,
  prochaine_facture date,                    -- l'adhésion reprise court jusqu'à cette date
  fin date,
  repris_le timestamptz,                     -- posé par la coordination une fois l'adhésion ou les sièges donnés sur CTG
  repris_message uuid REFERENCES public.messages_site(id) ON DELETE SET NULL,
  charge_le timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.cotisations_odoo ENABLE ROW LEVEL SECURITY; -- aucune politique : lecture par les fonctions seulement

-- Liste complète pour la coordination (rapprochement fait par le site).
CREATE FUNCTION public.cotisations_odoo_liste(p_acteur uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  RETURN (SELECT COALESCE(jsonb_agg(jsonb_build_object(
            'reference', c.reference, 'client', c.client, 'montant', c.montant, 'plan', c.plan, 'statut', c.statut,
            'debut', c.debut, 'prochaine_facture', c.prochaine_facture, 'fin', c.fin,
            'repris_le', c.repris_le, 'repris_message', c.repris_message) ORDER BY c.client), '[]'::jsonb)
          FROM public.cotisations_odoo c);
END;
$$;

-- Noter (ou annuler, p_repris = false) la reprise d'une ligne Odoo, liée à la demande traitée.
CREATE FUNCTION public.marquer_cotisation_reprise(p_reference text, p_message uuid, p_repris boolean DEFAULT true,
                                                  p_acteur uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM public.exiger_coordination(p_acteur);
  UPDATE public.cotisations_odoo
     SET repris_le = CASE WHEN p_repris THEN now() END,
         repris_message = CASE WHEN p_repris THEN p_message END
   WHERE reference = p_reference;
  IF NOT FOUND THEN RAISE EXCEPTION 'cotisation inconnue' USING ERRCODE = 'check_violation'; END IF;
END;
$$;

REVOKE ALL ON TABLE public.cotisations_odoo FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cotisations_odoo_liste(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.marquer_cotisation_reprise(text, uuid, boolean, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cotisations_odoo_liste(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.marquer_cotisation_reprise(text, uuid, boolean, uuid) TO authenticated, service_role;
