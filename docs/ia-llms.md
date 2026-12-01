# Le site lisible par les IA (et les moteurs)

Demande de PA du 1er décembre 2026 : que chaque page soit lue et référencée par les IA. Le site suit la convention
**llms.txt** (https://llmstxt.org), adoptée par les principaux assistants et outils d'IA.

## Ce que le site publie

| Adresse | Contenu |
| --- | --- |
| `/llms.txt` | Sommaire pour les IA : qui est Trois-Tiers, puis chaque page publique (titre, une phrase, lien vers sa version Markdown), par rubrique ; puis les articles Tiers à Tiers, les nouvelles publiques, les projets publics et les fiches des lieux. |
| `/llms-full.txt` | Tout le contenu public en un seul fichier Markdown (gardé une heure). |
| `/<page>.md` | Chaque page publique en Markdown : `/accompagner.md`, `/tiers-a-tiers/jachere.md`… (`/index.md` pour l'accueil). Chaque page HTML l'annonce (`<link rel="alternate" type="text/markdown">`). |
| `/sitemap.xml` | Le plan du site, pour les moteurs de recherche. |
| `/robots.txt` | Ce que les robots peuvent lire. |

**Rien n'est écrit à la main** : chaque version Markdown est produite à partir de la page elle-même, vue par un visiteur
anonyme (contenu de la page, sans menus, formulaires ni images ; liens complets, vers les versions `.md` quand elles
existent). Une page modifiée, un article ajouté, une nouvelle publiée : la version Markdown suit. Code : `src/lib/ia.ts`,
`src/lib/ia-pages.ts`, `src/middleware.ts`.

## Ce qui n'est jamais publié

- L'espace membre, l'administration, la connexion, les outils, les formulaires (`/membre`, `/admin`, `/outils`, `/proposer`…) :
  liste blanche dans `estPagePublique`, testée.
- Ce qui est réservé aux membres sur une page publique (nouvelles « membres », liste des appels, fiches de projets
  réservés) : la page est toujours rendue comme pour un visiteur anonyme.

## Ouvrir l'indexation (le jour de la mise en ligne)

Tant que le site n'est pas en ligne sur troistiers.space, l'indexation est **fermée** : chaque page porte `noindex`,
`robots.txt` interdit tout. Le jour du lancement, dans le `.env` du serveur :

```
SITE_URL=https://troistiers.space
INDEXATION_OUVERTE=true
```

puis redémarrer le site. `robots.txt` ouvre alors tout le site public, ferme l'espace membre et l'administration, et
indique le plan du site et `llms.txt`.

Ensuite (facultatif, mais utile) : déclarer le site dans Google Search Console et Bing Webmaster Tools (le plan du site
est `https://troistiers.space/sitemap.xml`).

## Ajouter une page publique

Ajouter son adresse à une rubrique de `src/lib/navigation.ts` (elle apparaît alors dans le menu, `llms.txt` et le plan
du site) et une phrase de description dans `DESCRIPTIONS` de `src/lib/ia.ts`. Un test vérifie que chaque page listée
existe et a sa description.
