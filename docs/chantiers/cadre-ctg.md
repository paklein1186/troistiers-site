# Cadre pour rejoindre : ce que ChangeTheGame doit reprendre (décisions de PA du 8/12)

Fiche pour la session ChangeTheGame. Le site troistiers.space tient le cadre **avant** la quête ; à l'activation, tout est
versé une seule fois dans la quête ; **ensuite tout vit dans ChangeTheGame** (le site lit en direct, et écrit par le MCP au nom
de la personne).

## Activation d'une quête (décisions de PA du 8/12, soir)

- **Le cadre est l'antichambre du contrat.** À l'activation, le cadre est versé dans la quête comme **contrat en brouillon**
  (`quest_contracts`) : ses rubriques en deviennent les premières sections ; valorisation et dépenses restent à remplir sur CTG
  si la quête partage de l'argent ; les parties prenantes qui avaient accepté le cadre sont invitées à signer. Ensuite, tout
  changement passe par un avenant voté. **Prérequis : corriger les signataires** (aujourd'hui `contract_signatories` n'accepte
  que `user_id = auth.uid()` : l'ajout des autres participants est refusé sans erreur visible, dans `ContractWizard.tsx` et
  `ContractTab.tsx`).
- **Deux pans par quête.**
  - **Travail et interactions**, pour les membres de la quête seulement : tâches, contrat (OCU), réunions, décisions,
    discussions (déjà réglées par les accès).
  - **Pan ouvert**, selon l'ouverture de la guilde ou le réglage de la quête : nouvelles du projet, besoins, proposer une
    contribution ; il permet à des personnes extérieures de participer. Le type de groupe du cadre le règle : transparent =
    public, semi-transparent = membres de la guilde, fermé = pas de pan ouvert.
- **Création** par `guild-quest-sync` `create`, ouverte pour l'activation manuelle seulement (rien d'automatique), déclenchée
  par **le référent ou la coordination**. CTG doit accepter le référent même s'il n'est pas admin de la guilde, sur la garantie
  du site (clé du site + jeton de la personne ; le site a vérifié : projet qualifié, référent, cadre publié).
- **Pont intermédiaire** : avant la création, le site présente toute la catégorisation CTG pré-remplie depuis le projet
  (nature, classe, ouverture, territoires, lieux et organisations reliés, étiquettes, équipe et niveaux, tâches, besoins, cadre →
  contrat), à relire et compléter, pour ne perdre ni information ni métadonnée. `create` doit donc accepter aussi territoires,
  liens d'organisations (`place_concerned`, `partner`, `funder`, `sponsor`) et thèmes.
- **Niveaux** (à confirmer avec les deux pans) : référent → `lead` ; partie prenante en édition → `equipe` ; partie prenante en
  lecture seule → accès au pan travail **sans écriture** (CTG n'a pas de « lecture seule » aujourd'hui : un membre qui voit le
  contenu peut écrire) ; personnes extérieures du pan ouvert → `suivi`.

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
