-- Retour en arrière de supabase/migrations/20261203160000_badges_handbook.sql (badges du Handbook, 3/12).
-- À lancer à la main, dans une transaction, sur la base où la migration a été appliquée :
--   psql "$TT_BASE_URL_SQL" -v ON_ERROR_STOP=1 -1 -f supabase/rollbacks/20261203160000_badges_handbook.sql
-- Remet les types de badges, les correspondances de profils et les attributions archivés ; retire les badges « Adhérent »
-- ajoutés par la conversion. Les badges accordés depuis par la recopie de ChangeTheGame restent ; la prochaine connexion
-- de chaque personne les remet d'aplomb. Les tables d'archive sont gardées (on peut relancer la migration ensuite).

DO $$
DECLARE
  v_motif constant text := 'handbook_3_12';
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.badge_types_archive WHERE motif = v_motif) THEN
    RAISE EXCEPTION 'Rien à défaire : la migration badges_handbook n''a pas été appliquée ici.';
  END IF;

  -- Types : remis tels qu'ils étaient (ceux qui n'existaient pas avant la migration restent).
  INSERT INTO public.badge_types (code, famille, libelle, niveau, droits, maitre)
  SELECT code, famille, libelle, niveau, droits, maitre FROM public.badge_types_archive WHERE motif = v_motif
  ON CONFLICT (code) DO UPDATE SET famille = EXCLUDED.famille, libelle = EXCLUDED.libelle, niveau = EXCLUDED.niveau,
    droits = EXCLUDED.droits, maitre = EXCLUDED.maitre;

  -- « Adhérent » déjà là et prolongés : fin d'origine remise.
  UPDATE public.badge_attributions ba SET fin = a.fin
  FROM public.badge_attributions_archive a WHERE a.motif_archive = v_motif || '_prolonge' AND a.id = ba.id;

  -- Badges « Adhérent » ajoutés par la conversion.
  DELETE FROM public.badge_attributions WHERE badge_code = 'adherent' AND motif LIKE 'Conversion Handbook 3/12%';

  -- Attributions archivées (anciens badges de statut, accompagnant à l'échelle du réseau).
  INSERT INTO public.badge_attributions (id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par,
                                         accorde_par, motif, debut, fin)
  SELECT id, personne_id, badge_code, portee_type, portee_id, source, statut, propose_par, accorde_par, motif, debut, fin
  FROM public.badge_attributions_archive a WHERE a.motif_archive = v_motif
    AND EXISTS (SELECT 1 FROM public.personnes p WHERE p.id = a.personne_id)
  ON CONFLICT DO NOTHING;

  -- Correspondances des profils.
  DELETE FROM public.profils_badges;
  INSERT INTO public.profils_badges (profil, badge_code)
  SELECT profil, badge_code FROM public.profils_badges_archive WHERE motif = v_motif;

  DELETE FROM public.badge_types_archive WHERE motif = v_motif;
  DELETE FROM public.badge_attributions_archive WHERE motif_archive IN (v_motif, v_motif || '_prolonge');
  DELETE FROM public.profils_badges_archive WHERE motif = v_motif;

  INSERT INTO public.journal (acteur_type, action, objet_type, objet_id, apres)
  VALUES ('systeme', 'badges_handbook_3_12_annule', 'badge_types', NULL, NULL);
END $$;
