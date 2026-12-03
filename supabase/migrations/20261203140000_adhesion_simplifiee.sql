-- Adhésion simplifiée (décision de PA du 3/12/2026) : une seule adhésion, 100 € par personne et par an ; une entité peut
-- payer des sièges pour plusieurs personnes. ChangeTheGame reste maître des adhésions, des sièges et des badges
-- d'appartenance ; la base Trois-Tiers en garde une copie, relue à chaque lecture du profil (comme le badge de statut).
-- Contrat avec ChangeTheGame : docs/adhesion/contrat-ctg.md.

-- 1. La formule unique « adherent » (profil du site « adherent ») donne le badge de statut « Adhérent » : N2, lecture,
--    comme « Citoyen soutenant ». Les anciens profils gardent leur correspondance (adhésions en cours).
INSERT INTO public.badge_types (code, famille, libelle, niveau, droits, maitre) VALUES
  ('adherent', 'statut', 'Adhérent', 2, '{lire}', 'changethegame')
ON CONFLICT (code) DO NOTHING;
INSERT INTO public.profils_badges (profil, badge_code) VALUES ('adherent', 'adherent')
ON CONFLICT (profil) DO NOTHING;

-- 2. Badges d'appartenance (guild-member-profile, changethegame#52) : les entités dont la personne fait partie dans la
--    guilde Trois-Tiers. Ils n'ouvrent aucun droit dans la base : ce sont les cartes d'accès qui ouvrent les projets.
CREATE TABLE public.appartenances (
  personne_id uuid NOT NULL REFERENCES public.personnes(id) ON DELETE CASCADE,
  entite_ctg text NOT NULL CHECK (entite_ctg IN ('GUILD', 'COMPANY')),
  entite_id text NOT NULL CHECK (entite_id ~ '^[A-Za-z0-9_-]{1,64}$'),
  entite_nom text NOT NULL CHECK (length(entite_nom) BETWEEN 1 AND 120),
  nature text CHECK (nature IS NULL OR nature ~ '^[a-z_]{1,40}$'),     -- lieu, reseau, collectif, fondation, acteur_public…
  statut text NOT NULL CHECK (statut IN ('validee', 'en_attente')),
  referent boolean NOT NULL DEFAULT false,                              -- la personne est référente des sièges de l'entité
  territoire_id text,
  territoire_nom text,
  depuis timestamptz,
  fin timestamptz,
  maj_le timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (personne_id, entite_ctg, entite_id)
);
ALTER TABLE public.appartenances ENABLE ROW LEVEL SECURITY;  -- aucune politique : lecture et écriture par le serveur

-- 3. Qui paie le siège de la personne (adhesion_par.siege) : { type: entite | personne, ctg, id, nom, destination, fin }.
--    null : elle paie elle-même, ou adhésion inconnue.
ALTER TABLE public.personnes ADD COLUMN payeur jsonb;

-- Recopie, à chaque lecture du profil CTG. p_appartenances NULL : CTG ne les connaît pas encore, rien n'est touché ;
-- un tableau : il remplace la liste. p_payeur_connu false : le payeur n'est pas touché ; true : p_payeur le remplace.
CREATE FUNCTION public.recopier_adhesion(p_personne uuid, p_appartenances jsonb, p_payeur jsonb, p_payeur_connu boolean)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  n integer := 0;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM personnes WHERE id = p_personne) THEN RETURN 0; END IF;
  IF p_appartenances IS NOT NULL AND jsonb_typeof(p_appartenances) = 'array' THEN
    DELETE FROM appartenances a WHERE a.personne_id = p_personne AND NOT EXISTS (
      SELECT 1 FROM jsonb_array_elements(p_appartenances) e WHERE e ->> 'ctg' = a.entite_ctg AND e ->> 'id' = a.entite_id);
    INSERT INTO appartenances (personne_id, entite_ctg, entite_id, entite_nom, nature, statut, referent, territoire_id,
                               territoire_nom, depuis, fin, maj_le)
    SELECT p_personne, e ->> 'ctg', e ->> 'id', left(e ->> 'nom', 120), nullif(e ->> 'nature', ''), e ->> 'statut',
           COALESCE((e ->> 'referent')::boolean, false), nullif(e ->> 'territoire_id', ''), nullif(e ->> 'territoire_nom', ''),
           nullif(e ->> 'depuis', '')::timestamptz, nullif(e ->> 'fin', '')::timestamptz, now()
    FROM jsonb_array_elements(p_appartenances) e
    ON CONFLICT (personne_id, entite_ctg, entite_id) DO UPDATE SET entite_nom = EXCLUDED.entite_nom, nature = EXCLUDED.nature,
      statut = EXCLUDED.statut, referent = EXCLUDED.referent, territoire_id = EXCLUDED.territoire_id,
      territoire_nom = EXCLUDED.territoire_nom, depuis = EXCLUDED.depuis, fin = EXCLUDED.fin, maj_le = now();
    GET DIAGNOSTICS n = ROW_COUNT;
  END IF;
  IF p_payeur_connu THEN
    UPDATE personnes SET payeur = CASE WHEN jsonb_typeof(p_payeur) = 'object' THEN p_payeur END WHERE id = p_personne;
  END IF;
  RETURN n;
END;
$$;
REVOKE ALL ON FUNCTION public.recopier_adhesion(uuid, jsonb, jsonb, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recopier_adhesion(uuid, jsonb, jsonb, boolean) TO service_role;
