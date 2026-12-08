-- Coordination tenue par ChangeTheGame (décision de PA du 8/12 : « on garde l'authentification via la cotisation et les
-- badges ChangeTheGame »). Être admin de la guilde Trois-Tiers sur CTG (profil « equipe », « Équipe coordination » dans
-- communaute.yaml) donne le badge Coordination (N5) de la base, recopié à chaque lecture du profil CTG ; ne plus l'être
-- le retire. Aucun badge à poser à la main. Un badge Coordination posé à la main (source « manuel ») n'est jamais touché.
CREATE FUNCTION public.recopier_coordination_ctg()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.profil = 'equipe' THEN
    INSERT INTO public.badge_attributions (personne_id, badge_code, source, motif)
    VALUES (NEW.id, 'coordination', 'changethegame', 'Admin de la guilde Trois-Tiers sur ChangeTheGame')
    ON CONFLICT DO NOTHING;
  ELSE
    UPDATE public.badge_attributions SET statut = 'expire', fin = now()
    WHERE personne_id = NEW.id AND badge_code = 'coordination' AND source = 'changethegame' AND statut = 'actif';
  END IF;
  RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.recopier_coordination_ctg() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER personnes_coordination_ctg
  AFTER INSERT OR UPDATE OF profil ON public.personnes
  FOR EACH ROW EXECUTE FUNCTION public.recopier_coordination_ctg();

-- Les admins déjà connus de la base le reçoivent tout de suite.
INSERT INTO public.badge_attributions (personne_id, badge_code, source, motif)
SELECT id, 'coordination', 'changethegame', 'Admin de la guilde Trois-Tiers sur ChangeTheGame'
FROM public.personnes WHERE profil = 'equipe'
ON CONFLICT DO NOTHING;
