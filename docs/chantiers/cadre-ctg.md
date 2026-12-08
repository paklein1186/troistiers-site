# Cadre pour rejoindre : ce que ChangeTheGame doit reprendre (décisions de PA du 8/12)

Fiche pour la session ChangeTheGame. Le site troistiers.space tient le cadre **avant** la quête ; à l'activation, tout est
versé une seule fois dans la quête ; **ensuite tout vit dans ChangeTheGame** (le site lit en direct, et écrit par le MCP au nom
de la personne).

## Cadre et contrat (option B)

Deux documents distincts :
- le **cadre** sert à entrer dans le projet (intention, engagements, attentes, confidentialité, type de groupe, qui peut entrer,
  durée, conditions de sortie, personnes pressenties) ;
- le **contrat de quête** (`quest_contracts`, module OCU) ne vient qu'ensuite, pour les quêtes où l'on partage de l'argent ou de
  la valeur. Il reprend l'intention et les modalités du cadre comme point de départ. Un cadre dont l'enveloppe est « prévue »
  pousse le référent à activer la quête : l'enveloppe se décide dans le contrat.

## Rubriques (clés JSON de `modalites`, telles que le site les verse)

| Clé | Valeurs |
| --- | --- |
| `reunions` | `aucune`, `ponctuelles`, `regulieres` |
| `reunions_note` | texte |
| `enveloppe` | `absente`, `prevue` |
| `attentes` | texte |
| `confidentialite_niveau` | `ouverte`, `interne`, `intime` |
| `confidentialite` | texte (usage des contenus) |
| `type_groupe` | `transparent`, `semi_transparent`, `ferme` |
| `qui_peut_entrer`, `duree`, `sortie` | texte |

Plus `intention` (texte), `pressenties` (liste de noms), `version`, `publie_le`. Textes : 2000 caractères au plus.

## Réglages à appliquer des deux côtés

- **Mode d'entrée**, réglé par quête par le référent ou la coordination : `ouvert` (acceptée dès que le cadre et les modalités
  sont validés), `sous_validation` (le référent accepte ou refuse), `ferme` (invitations seulement). Il suit le chantier dans la
  quête à l'activation.
- **Rejoindre** : même formulaire en trois étapes obligatoires (valider le cadre actuel, accepter les modalités actuelles,
  intention en une phrase). Réutiliser `quest_access_requests` / `quest_access_grants`.
- **Intention** : **300 caractères au plus, contrôlés par la base** (pas seulement par le formulaire) ; affichée sous le nom de
  la personne partout où la liste des membres apparaît (tagline) ; modifiable par la personne.
- **Droits des membres** : édition par défaut ; le référent les règle personne par personne (lecture ou édition).
- **Nouvelle version du cadre** : les membres sont prévenus ; celui qui ne l'a pas acceptée garde son accès **en lecture seule**
  jusqu'à l'accepter ; le référent peut lui rendre l'édition. Pour chaque membre : version acceptée et date. Le tableau de
  coordination liste les membres qui ne l'ont pas acceptée.
- **Administration** : le référent ou la coordination, personne d'autre.

Côté site : migrations `20261209230000_cadre_projet.sql` et `20261209240000_cadre_modalites.sql`, modèles par type de projet
dans `src/lib/cadre.ts`.
