-- Badges du Handbook des membranes et badges (3/12/2026), point 4 de l'audit du 3/12.
-- Handbook : https://claude.ai/artifact/4MWn7P7p18FJviZvAUkeu8. Il remplace la décision 1A du 28/11 (« lieux en N3 »).
--
-- 1. « Adhérent » est le seul badge de statut payant : N2, maître ChangeTheGame.
-- 2. Tous les profils payants (anciens compris) donnent « Adhérent » ; « Observateur » reste « Observateur ».
-- 3. Citoyen soutenant, Membre sympathisant, Membre lieu, Allié et Partenaire territorial disparaissent : leurs
--    attributions sont archivées, et chaque porteur actif reçoit « Adhérent » (même fin ; sans fin l'emporte), comme
--    ChangeTheGame l'a fait de son côté (migration CTG 20261213090000_convert_pack_roles.sql).
-- 4. « Accompagnant » devient une carte d'accès (contextuelle) : elle ne donne plus de niveau dans tout le réseau, seulement
--    sur le projet ou le groupe où elle est accordée. Ses attributions réseau sont archivées et converties en « Adhérent ».
-- 5. N3 = contributeurs d'un projet et financeurs seulement : Financeur passe en badge de fonction N3 (accordé par la
--    coordination, jamais touché par la recopie de CTG) ; Effectif descend en N2 (statut de gouvernance, pas un accès) ;
--    Actif reste N3 (contributeur, le temps d'une mission).
--
-- Rien n'est effacé sans copie : badge_types_archive, badge_attributions_archive, profils_badges_archive.
-- Retour en arrière : supabase/rollbacks/20261203160000_badges_handbook.sql (à lancer à la main).

CREATE TABLE IF NOT EXISTS public.badge_types_archive (LIKE public.badge_types);
ALTER TABLE public.badge_types_archive ADD COLUMN IF NOT EXISTS archive_le timestamptz NOT NULL DEFAULT now();
ALTER TABLE public.badge_types_archive ADD COLUMN IF NOT EXISTS motif text;
CREATE TABLE IF NOT EXISTS public.badge_attributions_archive (LIKE public.badge_attributions);
ALTER TABLE public.badge_attributions_archive ADD COLUMN IF NOT EXISTS archive_le timestamptz NOT NULL DEFAULT now();
ALTER TABLE public.badge_attributions_archive ADD COLUMN IF NOT EXISTS motif_archive text;
CREATE TABLE IF NOT EXISTS public.profils_badges_archive (LIKE public.profils_badges);
ALTER TABLE public.profils_badges_archive ADD COLUMN IF NOT EXISTS archive_le timestamptz NOT NULL DEFAULT now();
ALTER TABLE public.profils_badges_archive ADD COLUMN IF NOT EXISTS motif text;
-- Lecture et écriture par le serveur seulement, comme le reste de la base.
ALTER TABLE public.badge_types_archive ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.badge_attributions_archive ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profils_badges_archive ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  v_motif constant text := 'handbook_3_12';
  retires constant text[] := ARRAY['citoyen_soutenant', 'membre_sympathisant', 'membre_lieu', 'allie', 'partenaire_territorial'];
  convertis constant text[] := retires || ARRAY['accompagnant'];
  touches constant text[] := convertis || ARRAY['adherent', 'financeur', 'effectif'];
  n_convertis integer;
BEGIN
  -- Copies avant tout changement.
  INSERT INTO public.badge_types_archive (code, famille, libelle, niveau, droits, maitre, motif)
  SELECT code, famille, libelle, niveau, droits, maitre, v_motif FROM public.badge_types WHERE code = ANY (touches);
  INSERT INTO public.profils_badges_archive (profil, badge_code, motif) SELECT profil, badge_code, v_motif FROM public.profils_badges;
  INSERT INTO public.badge_attributions_archive (id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par,
                                                 accorde_par, motif, debut, fin, motif_archive)
  SELECT id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par, accorde_par, motif, debut, fin, v_motif
  FROM public.badge_attributions
  WHERE badge_code = ANY (retires) OR (badge_code = 'accompagnant' AND portee_type = 'reseau');
  -- Les « Adhérent » déjà là dont la fin va être prolongée : leur fin d'origine, pour le retour en arrière.
  INSERT INTO public.badge_attributions_archive (id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par,
                                                 accorde_par, motif, debut, fin, motif_archive)
  SELECT id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par, accorde_par, motif, debut, fin,
         v_motif || '_prolonge'
  FROM public.badge_attributions a
  WHERE a.badge_code = 'adherent' AND a.portee_type = 'reseau' AND a.statut = 'actif'
    AND EXISTS (SELECT 1 FROM public.badge_attributions o WHERE o.personne_id = a.personne_id AND o.statut = 'actif'
                AND o.portee_type = 'reseau' AND o.badge_code = ANY (convertis));

  -- 1. Adhérent : N2, maître ChangeTheGame.
  INSERT INTO public.badge_types (code, famille, libelle, niveau, droits, maitre)
  VALUES ('adherent', 'statut', 'Adhérent', 2, '{lire}', 'changethegame')
  ON CONFLICT (code) DO UPDATE SET famille = 'statut', niveau = 2, droits = '{lire}', maitre = 'changethegame';

  -- 3 et 4. Les porteurs actifs reçoivent « Adhérent » (une seule attribution par personne, la fin la plus lointaine),
  -- sauf s'ils l'ont déjà ; sa fin est alors prolongée si besoin.
  WITH porteurs AS (
    SELECT personne_id, CASE WHEN bool_or(fin IS NULL) THEN NULL ELSE max(fin) END AS fin,
           (array_agg(source ORDER BY (source = 'changethegame') DESC))[1] AS source,
           string_agg(DISTINCT badge_code, ', ') AS anciens
    FROM public.badge_attributions
    WHERE statut = 'actif' AND portee_type = 'reseau' AND badge_code = ANY (convertis)
    GROUP BY personne_id
  ), prolongees AS (
    UPDATE public.badge_attributions ba SET fin = CASE WHEN ba.fin IS NULL OR p.fin IS NULL THEN NULL ELSE greatest(ba.fin, p.fin) END
    FROM porteurs p
    WHERE ba.personne_id = p.personne_id AND ba.badge_code = 'adherent' AND ba.portee_type = 'reseau' AND ba.statut = 'actif'
    RETURNING ba.personne_id
  )
  INSERT INTO public.badge_attributions (personne_id, badge_code, source, statut, fin, motif)
  SELECT p.personne_id, 'adherent', p.source, 'actif', p.fin, 'Conversion Handbook 3/12 (' || p.anciens || ')'
  FROM porteurs p WHERE p.personne_id NOT IN (SELECT personne_id FROM prolongees);
  GET DIAGNOSTICS n_convertis = ROW_COUNT;

  INSERT INTO public.journal (acteur_type, action, objet_type, objet_id, apres)
  VALUES ('systeme', 'badges_handbook_3_12', 'badge_types', NULL,
          jsonb_build_object('retires', retires, 'carte', 'accompagnant', 'adherents_ajoutes', n_convertis));

  -- 2. Profils : tout profil payant donne « Adhérent » (le site n'envoie plus que observateur, adherent, equipe).
  UPDATE public.profils_badges SET badge_code = 'adherent' WHERE profil <> 'observateur';
  INSERT INTO public.profils_badges (profil, badge_code) VALUES ('adherent', 'adherent'), ('equipe', 'adherent')
  ON CONFLICT (profil) DO UPDATE SET badge_code = 'adherent';

  -- 3. Badges retirés : attributions (copiées plus haut) puis types.
  DELETE FROM public.badge_attributions WHERE badge_code = ANY (retires);
  DELETE FROM public.badge_types WHERE code = ANY (retires);

  -- 4. Accompagnant : carte d'accès contextuelle ; plus d'attribution à l'échelle du réseau.
  DELETE FROM public.badge_attributions WHERE badge_code = 'accompagnant' AND portee_type = 'reseau';
  UPDATE public.badge_types SET famille = 'contextuel', libelle = 'Accompagnant (carte d''accès)', niveau = 3,
    droits = '{lire,contribuer}', maitre = 'changethegame'
  WHERE code = 'accompagnant';

  -- 5. Niveaux : N3 = contributeurs d'un projet et financeurs.
  UPDATE public.badge_types SET famille = 'fonction', niveau = 3, maitre = 'trois_tiers', libelle = 'Financeur'
  WHERE code = 'financeur';
  UPDATE public.badge_types SET niveau = 2, droits = '{lire}' WHERE code = 'effectif';
END $$;
