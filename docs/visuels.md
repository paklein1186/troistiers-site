# Visuels du site

- **Photos d'en-tête** : `data/visuels.yaml` (chemin de page → fichier de `public/visuels/`, cadrage facultatif).
  Après avoir ajouté ou changé une photo : `node scripts/optimiser-visuels.mjs` (tire une version `.webp` allégée, servie à la place).
  Puis `node scripts/images-partage.mjs` : images d'aperçu des liens partagés (1200 × 630, `public/partage/`) et icônes du téléphone.
  Base.astro pose la photo à droite du bandeau `.hero` (au-dessus sur téléphone). Une page absente du fichier garde
  son bandeau sans photo. Photos choisies le 2/12/2026 dans le Drive de Trois-Tiers (sélection complète et choix :
  https://claude.ai/artifact/7cNsVAhspKxuZmSXnGctQa).
- **Droits** : Trois-Tiers dispose des droits sur les photos retenues (confirmé par PA le 2/12/2026). Si une
  personne demande à être retirée d'une photo, la remplacer dans `data/visuels.yaml`.
- **Préparation d'une photo** : 1400 px au plus, JPEG qualité 76, sans métadonnées (ni EXIF ni GPS).
- **Logo** : le symbole (trois carrés décalés et un petit carré plein) est redessiné en SVG dans l'en-tête et dans
  `public/favicon.svg`. Version complète (avec « Essaimage de tiers-lieux ruraux ») : `public/logo-trois-tiers.png`
  (noir) et `public/logo-trois-tiers-blanc.png` (pour fond sombre), tirées de la charte graphique. Aucun SVG
  d'origine trouvé : à demander (fichier Canva ou PDF de la charte).
