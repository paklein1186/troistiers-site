# Version anglaise (pages publiques)

Décision de PA du 2/12/2026 : **pages publiques seulement**, **fichiers de traduction relus** (pas de traduction
automatique à la volée). L'espace membre reste en français ; les nouvelles du Pilote, les projets, l'agenda (Odoo) et
les articles Tiers à Tiers restent en français (un bandeau le dit sur chaque page anglaise).

## Comment ça marche

- `/en/<page>` : le serveur rend la page française, puis remplace chaque bloc de texte par sa traduction lue dans
  `i18n/en.yaml` (clé = texte français, valeur = anglais). Les liens vers les pages publiques mènent à leur version
  anglaise. Un texte sans traduction reste en français : rien ne casse. Code : `src/lib/traduction.ts`, middleware.
- Les repères `<1>…</1>` dans une clé marquent un lien ou du gras : la traduction les garde (l'ordre peut changer).
  Si les repères ne correspondent pas, le bloc reste en français.
- Une zone à ne jamais traduire porte `data-no-translate` (ex. le corps des articles Tiers à Tiers).
- Bouton **EN / FR** dans l'en-tête ; balises `hreflang` ; pages `/en/…` dans `sitemap.xml`.

## Tenir l'anglais à jour

Quand un texte français change, sa clé change : l'ancienne traduction ne s'applique plus et le français s'affiche.

1. Lancer le site (`npm run dev`), puis `npm run i18n:manquants` : la liste des textes sans traduction, par page,
   est écrite dans `i18n/a-traduire.yaml`.
2. Remplir les valeurs (ou demander à Claude), recopier les entrées dans `i18n/en.yaml`.
3. Faire relire par une personne anglophone quand c'est possible.

Le dictionnaire est relu toutes les minutes : une correction de `i18n/en.yaml` sur le serveur s'applique sans redémarrer.
