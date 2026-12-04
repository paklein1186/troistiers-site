# Contrat de données du Pilote, version 1 (1.0, 1.1, 1.2)

**Version en cours : 1.2** (1/12/2026, communications et opportunités). Le site lit aussi la 1.1, la 1.0 et l'export d'avant le contrat.

Décision D du 27/11/2026 : **l'artefact Pilote est le laboratoire, la base Trois-Tiers est la source de vérité.**
L'artefact invente la forme et ce qu'on extrait des comptes rendus ; les données vivent dans la base, qui les affiche
sur le site selon les droits de chacun. Ce contrat dit, en clair, ce que l'artefact envoie et ce que la base renvoie.

- Version technique exacte : [`schemas/pilote-v1.json`](../../schemas/pilote-v1.json) (JSON Schema).
- Côté base : `importer_pilote_missions` (migration `20261127100000_pilote_contrat_v1.sql`).
- Exemple réel anonymisé : [`tests/fixtures/pilote-v1-anonyme.json`](../../tests/fixtures/pilote-v1-anonyme.json).

## Ce que l'artefact envoie

Un seul objet JSON, l'« export ». **Depuis le 27/11, l'artefact envoie la v1.0.**

- **Canal actuel** : un agent planifié sur le Mac de l'équipe dépose `pilote-33-export.json` dans le dossier Drive
  « Trois-Tiers 3/3 / Synchro site », du lundi au vendredi à 9 h 52, 11 h 52, 13 h 52 et 15 h 52 (Bruxelles). Chaque envoi
  est un **nouveau fichier** ; l'ancien part à la corbeille. Le site (voir `docs/synchro-pilote.md`) lit le plus récent
  des fichiers `pilote….json` du dossier ; s'il ne se lit pas ou n'a pas `schema_version` et `tasks`, l'import est
  refusé et **les données précédentes restent**.
- **Allègement** : le connecteur Drive refuse les fichiers trop lourds (1,2 Mo refusé). L'artefact vise 900 Ko et
  allège par paliers (journal sans copies avant/après ; puis 120 entrées de journal et propositions des 30 derniers
  jours ; puis 40 entrées et propositions en attente). **Tâches, missions, absences, points hebdo et config partent
  toujours en entier.** Le palier appliqué est dans `contrat.allegement`. L'export complet reste possible à la main.
- **Plus tard** : envoyé directement par le connecteur du site (étape 5), sans fichier.

| Champ | Obligatoire | Ce que c'est |
| --- | --- | --- |
| `schema_version` | oui | Version du contrat : `"1.0"`, puis `"1.1"`, `"1.2"`… |
| `exported_at` | oui | Date et heure de l'export. |
| `contrat` | non | Ce que l'artefact déclare : `version`, `decision`, `regles` (calcul de chaque champ), `taches` (nombre), `suppressions_signalees`, `allegement`. |
| `tasks` | oui | Les tâches. |
| `missions` | oui | Les missions (chacune devient un projet de la base). |
| `absences` | non | Les indisponibilités de l'équipe. |
| `proposals` | non | Les propositions des agents et leurs décisions. |
| `journal` | non | Le journal des modifications. |
| `config` | non | `members` (codes des personnes : `k` code, `n` nom) et `chantiers` (couloirs : `k` code, `n` nom). |
| `artefact`, `titre` | non | Adresse de l'artefact, titre du Pilote. |

### Règles pour tous les objets (tâches, missions, absences, propositions, journal)

1. **Un identifiant stable** (`id`) : donné une fois par l'artefact, **jamais régénéré**, même si le titre change.
   C'est lui qui relie l'objet à sa copie dans la base.
2. **`maj_le`** : date et heure de la dernière modification de l'objet (format ISO, par exemple
   `2026-11-27T09:30:00Z`). Elle servira à départager les modifications quand le site et l'artefact écriront tous deux.
   Côté artefact : `updated_at`, sinon `created_at` ; propositions : `decided_at` (sinon `created_at`) ; journal :
   `undone_at`, sinon `ts`. **`maj_par`** : qui a fait cette dernière modification.
3. **`provenance`** : `artefact` (saisi ou validé dans l'artefact), `site`, `ctg` (ChangeTheGame) ou `agent` (la
   dernière écriture vient d'un agent et attend un regard humain ; pour les propositions et le journal, c'est l'auteur
   qui compte). Une tâche nouvelle de provenance `agent` arrive **en proposition** : elle attend qu'un humain la valide.
4. **Une suppression se signale** par `"supprime": true` (les autres objets portent `"supprime": false`). **Un objet
   absent de l'export n'est jamais supprimé** : on peut envoyer un export partiel sans risque. Une tâche supprimée
   arrive **sans titre**, en fin de liste : `{id, supprime: true, maj_le, maj_par, provenance, motif, fusionnee_dans,
   dernier_journal}`, avec `motif` = `suppression` ou `fusion` (et alors `fusionnee_dans` = la tâche qui la remplace).
   Elle est retirée, jamais affichée.

Les identifiants des tâches ont la forme `CHANTIER-NN` (`GOUV-23`, `SPW-03`…) et restent les mêmes à vie, même si la
tâche est renommée ou change de chantier.

### Les tâches (`tasks`)

| Champ | Obligatoire | Dans la base |
| --- | --- | --- |
| `id`, `maj_le`, `provenance` | oui | référence, date de modification, provenance (`artefact` devient `pilote`) |
| `title` | oui | titre |
| `status` | non | `todo` à faire, `doing` en cours, `done` fait, `block` bloqué |
| `mission` | non | identifiant de la mission ; vide = tâche générale du Pilote |
| `chantier` | non | couloir (code de `config.chantiers`) |
| `pilot`, `contributors` | non | personnes (codes de `config.members`) |
| `start`, `end`, `milestone` | non | début, échéance, jalon |
| `subtasks` | non | sous-tâches dans l'ordre : `t` texte, `d` faite, `id`, `maj_le`. **1.1** : `id` gardé à vie (`st-` + 8 caractères ; à défaut `<ID>~s<empreinte du texte>`) et `maj_le` propre à la sous-tâche, **obligatoires**. Le site repère chaque sous-tâche par son `id` ; une sous-tâche absente du tableau est retirée |
| `notes_liste` | non | une entrée `{id, texte, maj_le}` par ligne de `notes` (`<ID>~n<empreinte>`) |
| `deps`, `estimate_h`, `notes`, `source` | non | dépendances, estimation en heures, notes, d'où vient la tâche |
| `supprime`, `motif`, `fusionnee_dans`, `dernier_journal` | non | suppression signalée (voir les règles) |

### Les missions (`missions`)

| Champ | Obligatoire | Dans la base |
| --- | --- | --- |
| `id`, `maj_le`, `provenance` | oui | référence du projet, date, provenance |
| `name` | oui | titre du projet |
| `statut` | non | `active`, `veille` (en pause), `cloturee` (close) |
| `type`, `lieu`, `referent` | non | type, territoire, référent (code de personne) |
| `context_md`, `requests_md`, `next_actions`, `sources`, `last_activity` | non | fiche du projet (réservée à l'équipe) |
| `supprime` | non | `true` = la mission est **close et gardée**, jamais effacée (l'historique reste). **1.1** : l'entrée supprimée n'a plus de nom : `{id, supprime, maj_le, maj_par, provenance, motif, fusionnee_dans, titre}` |

### Absences et propositions

- `absences` : `id`, `maj_le`, `provenance`, `who` (code de personne), `start` obligatoires ; `end`, `label` facultatifs.
  **1.1** : une absence supprimée arrive comme une mission supprimée (sans `who` ni `start`, avec `titre`).
- **Traces de suppression (1.1)** : pour chaque tâche, mission ou absence supprimée, le site garde titre, date, auteur,
  motif et `fusionnee_dans`. L'équipe du projet voit « supprimée le … par … » et le renvoi vers la tâche qui a absorbé
  une tâche fusionnée.
- `proposals` : `id`, `maj_le`, `provenance`, `kind`, `status` obligatoires ; le reste (tâche visée, texte, raison,
  décision…) est gardé tel quel dans l'historique.

## Ce que le site ne lit pas encore

Ces champs sont **dans le contrat** (ils ne sont plus signalés comme inconnus) mais le site ne s'en sert pas encore.
Les utiliser est un changement de structure : bac à sable, puis fiche de proposition (`docs/pilote/proposition.md`).

| Champ | Aujourd'hui | Plus tard |
| --- | --- | --- |
| `maj_par` | gardé pour l'affichage des tâches et des absences (« dernière modification par » sur la fiche) ; pas encore pour les missions | règles de conflit de l'étape 5 |
| `contrat` (`allegement`, `regles`…) | ignoré | affiché dans le bilan d'import |

**Repris pour l'affichage (option A de PA, rattrapage du 1/12 ; migration `20261208120000_pilote_affichage.sql`)**, sans
changement de version du contrat et sans geste d'écriture sur le site (la copie reste en lecture) :

| Champ | Ce que le site en fait |
| --- | --- |
| `tasks[].notes_liste` | notes datées, une par ligne, sur la fiche de la tâche (le texte brut `notes` reste gardé) |
| `hebdo_points` | vue « Hebdo » : points à inscrire, placés à l'ODJ, hebdos précédentes ; remplacés à chaque synchronisation |
| `absences[].source` | étiquette « grille » sur les congés venus de la grille des prestations |
| `proposals[].keep_id`, `drop_id`, `task`, `text`, `reason_reject`, `decided_at`, `result_task` | carte complète de la salle d'attente (vue de fusion, tableau des changements, issue) |
| `journal[].undone_at` (et `before` / `after`, déjà gardés) | « avant → après » et « annulé le … » dans le journal |

Ces compléments sont rangés dans `pilote_complements` et lus par `affichage_pilote()` (équipe du Pilote, niveau 4, puis
niveau 4 sur la mission d'un point d'hebdo) ; `historique_pilote()` renvoie aussi les détails des propositions et du journal.

## Données sensibles

L'export contient de la comptabilité, des absences et des notes internes. Sur le site, **le Pilote entier est réservé à
l'équipe** (projet racine sensible), les absences et les notes des tâches aussi. Une mission devient plus largement
visible **selon le gradient décidé par PA le 25/11** (défaut par famille : socle sensible, coordination et groupes de
travail semi-sensibles), et rien n'en sort en public sans **résumé validé**. La session de l'artefact proposait
(27/11) de tout réserver à l'équipe par défaut ; **décision de PA du 27/11 : option A, on garde le gradient du 25/11.**

## Journal des retours (étape 4, provisoire)

Tant que l'artefact écrit par fichier, ce qui se fait sur le site lui revient par un **journal des retours** que la
coordination copie depuis `/membre/pilotes/pilote-33/retours` et colle dans l'artefact. Même contrat, version 1.0 :

```json
{
  "schema_version": "1.0",
  "type": "retours",
  "depuis": "2026-11-27T13:50:41Z",
  "genere_le": "2026-11-28T09:00:00Z",
  "retours": [
    { "id": "site-r-…", "maj_le": "…", "maj_par": "eve", "provenance": "site",
      "action": "statut_tache", "tache": "GOUV-23", "valeur": "done" },
    { "id": "site-r-…", "maj_le": "…", "maj_par": "isa", "provenance": "site",
      "action": "sous_tache", "tache": "SPW-03", "sous_tache": "SPW-03~s4f2a1c", "rang": 2, "valeur": true },
    { "id": "site-r-…", "maj_le": "…", "maj_par": "yan", "provenance": "site",
      "action": "commentaire", "tache": "GOUV-23", "texte": "…" },
    { "id": "site-r-…", "maj_le": "…", "maj_par": null, "provenance": "site",
      "action": "candidature", "mission": "lieu-a", "texte": "…" },
    { "id": "site-r-…", "maj_le": "…", "maj_par": "pa", "provenance": "site",
      "action": "proposition", "mission": "lieu-a", "titre": "…", "texte": "…" }
  ]
}
```

- `maj_par` est le **code de personne de l'artefact** (`pa`, `eve`, `yan`, `isa`…) quand la personne du site y est
  reliée, sinon `null`.
- Chaque retour a un `id` stable : l'artefact peut ignorer un retour déjà appliqué.
- Un `statut_tache` ou une `sous_tache` s'applique seulement si la tâche n'a pas été modifiée dans l'artefact après
  `maj_le` (sinon : à l'arbitrage, dans la salle d'attente). Une `candidature` ou une `proposition` va toujours dans la
  salle d'attente.
- À l'import suivant, le site vérifie que l'export de l'artefact a bien intégré ces retours et signale les écarts :
  un `statut_tache` ou une `sous_tache` est soldé quand l'export a le même statut ou la même coche ; un
  `commentaire`, une `proposition` ou une `candidature` est soldé quand l'export **cite son `id`** (`site-r-…`,
  `site-c-…`), par exemple dans `source` de l'entrée de journal ou de la proposition créée par l'artefact.
- Un `sous_tache` porte `sous_tache` (identifiant de la sous-tâche dans l'artefact, 1.1) et `rang` (1 pour la
  première ; seul repère pour une sous-tâche importée avant la 1.1).
- **Sur le site** : sur la fiche d'une mission du Pilote, l'équipe change un statut, coche une sous-tâche, commente
  ou propose une tâche comme d'habitude ; la copie ne bouge pas (« ⏳ envoyé à l'artefact ») jusqu'à l'import qui
  l'intègre. La coordination produit le journal sur `/membre/pilotes/pilote-33/retours`.

## Ce que la base renvoie

Après chaque import, un **bilan** (affiché dans l'onglet « Agents & journal » du Pilote sur le site, et noté dans le
journal de la base) :

| Champ | Ce que c'est |
| --- | --- |
| `version` | version du contrat lue (`"0"` = export d'avant le contrat) |
| `missions`, `taches`, `sous_taches`, `absences`, `historique` | ce qui a été lu |
| `retirees`, `missions_closes` | suppressions appliquées |
| `champs_ignores` | champs inconnus de cette version, ignorés (par exemple `tasks.priorite_ia`) |
| `avertissements` | ce qu'il faudrait corriger sans que ce soit bloquant |
| `alias_non_relies` | codes de personnes pas encore reliés à un compte du site |

À l'étape 5, la base renverra aussi les données elles-mêmes à l'artefact (outil `pilote_lire`), au même format.

## Versions

- **Version mineure** (`1.0` → `1.1`) : un champ **ajouté, facultatif, compatible**. La base accepte une version mineure
  plus récente qu'elle ne connaît pas : elle **ignore les champs inconnus et les note** dans le bilan et le journal.
  C'est la voie normale d'une nouvelle fonction (paquet, étape 3 : voir `docs/pilote/NOUVEAUTES.md`).
- **Version majeure** (`1.x` → `2.0`) : un champ **renommé ou supprimé**. À éviter. La base **refuse** une version
  majeure qu'elle ne connaît pas, sans rien écrire ; il faut alors migrer les deux côtés ensemble.
- Un export v1 **incomplet** (un objet sans `id`, `maj_le` ou `provenance`) est refusé en entier, avec la liste des
  premiers manques. Rien n'est écrit à moitié.

### Période de transition

L'artefact actuel n'envoie pas encore `schema_version` : un export **sans** `schema_version` est encore accepté
(« version 0 »), importé comme avant, avec un avertissement. Dans ce cas seulement, un objet absent de l'export est
retiré comme avant. Ce passage sera fermé quand l'artefact enverra la v1.

## Ce qui a été demandé à l'artefact (fait le 27/11)

> L'export « Exporter tout (JSON) » du Pilote 3/3 doit suivre le contrat de données v1 du site Trois-Tiers :
> 1. ajouter à la racine `"schema_version": "1.0"` ;
> 2. garder les identifiants (`id`) des tâches, missions, absences et propositions **stables** : ne jamais les régénérer ;
> 3. ajouter sur chaque tâche, mission, absence et proposition `maj_le` (date et heure ISO de la dernière
>    modification) et `provenance` (`"artefact"` pour ce qui est saisi dans l'artefact, `"agent"` pour ce qu'un agent
>    a créé sans validation humaine) ;
> 4. ne plus faire disparaître un objet supprimé : le garder dans l'export avec `"supprime": true` ;
> 5. ne rien renommer ni retirer d'autre ; un nouveau champ est permis s'il est facultatif (il sera ignoré et signalé
>    tant que le site ne le connaît pas).
>
> Le schéma exact est dans `schemas/pilote-v1.json` du dépôt troistiers-site.

## Tester

- **Vérifier un vrai export avant l'import** (rien n'est envoyé nulle part) :
  `npm run valider-pilote -- "<chemin du dossier Synchro site>"` (ou le chemin du fichier). Dit si la base l'importera,
  sinon pourquoi, et signale l'allègement, les entrées de journal sans `before`/`after` (acceptées) et les champs que
  la base ignorerait.

- `npm test` : le schéma accepte l'export réel anonymisé, accepte un champ inconnu, refuse une version 2.0 et un
  export sans les champs de la v1.
- `scripts/tester-base.sh` (fichier `supabase/tests/pilote_contrat.sql`) : import v1, suppression appliquée, mission
  close, version mineure plus récente, refus d'une v2, d'une version illisible et d'un export incomplet sans rien écrire,
  export d'avant le contrat encore accepté.
- Nouveau jeu de test : `node scripts/anonymiser-pilote.mjs <export réel.json> <sortie.json>` (échantillon) ou avec
  `--tout`. Textes, personnes, chantiers et identifiants sont remplacés ; seules la forme, les dates et les valeurs
  d'énumération restent. **Ne jamais déposer d'export réel dans le dépôt.**

## Version 1.2 (prévue) : propositions de l'artefact sur la diffusion et la présentation

Acceptée par PA le 27-28/11, à envoyer par l'artefact quand il sera prêt (le site l'accepte alors en 1.x) :

| Champ (par mission) | Valeurs | Ce que le site en fait |
|---|---|---|
| `diffusion_proposee` | `sensible`, `semi_sensible`, `transparent` | Plus fermé que l'actuel : appliqué tout de suite. Plus ouvert : jamais sans validation de la coordination. |
| `type_quete_propose` | `accompagnement`, `groupe_travail`, `expedition`, `autre` | Proposition ; la coordination valide (sinon le site garde sa valeur par défaut : mission liée à un lieu = accompagnement). |
| `taille_proposee` | 1, 2, 3 | Proposition ; défaut du site : accompagnement 1, groupe de travail et expédition 3, autre 2. |
| `enjeu_court_propose` | 2 mots, 40 caractères au plus | Proposition ; validée avec le résumé public. |

Le site reste maître de ces informations (décision du 28/11) : elles servent à la diffusion, que le gel du 27/11 laisse
ouverte. Un client sensible (ex. la mission « À Spa ») se signale par `diffusion_proposee: "sensible"`, appliqué tout de suite.

## Version 1.2 : communications, opportunités, fiches (1/12/2026)

Décision de PA du 1/12/2026 (option A) : ce qui sert à la **diffusion** part dans l'export, sous trois clés facultatives.
Un export 1.1 reste valable ; un export 1.2 sans ces clés aussi. Mêmes règles que le reste du contrat : `id` stable,
`maj_le`, `provenance`, suppression par `supprime: true`, un objet absent n'est jamais supprimé. Côté base :
`importer_pilote_com` (migration `20261201120000_pilote_communications.sql`), appelé par le site après l'import principal.

**Principe : l'artefact n'envoie que ce qui peut sortir.** Les champs de travail interne restent dans l'artefact.

### `communications` (depuis `com_posts`)

Seulement les posts au `status` `validated`, `scheduled` ou `published`, à la `diffusion` `public` ou `whatsapp`, et non
`sensitive`. Un post qui cesse de l'être (repassé en interne, abandonné, devenu sensible) est renvoyé une fois avec son
nouveau statut ou avec `supprime: true` : le site le retire.

| Champ | Depuis | Sens |
| --- | --- | --- |
| `id`, `maj_le`, `provenance` | `id`, `updated_at` | identifiant stable, dernière modification |
| `titre` | `channels.tierslieux.title`, sinon `title` | titre public |
| `texte` | `channels.tierslieux.text`, sinon `newsletter`, sinon `linkedin` | texte public |
| `resume` | `channels.*.summary`, sinon `angle` | une ou deux phrases |
| `ligne` | `line` | catégorie (lieu, capitalisation, evenement, chantier…) |
| `statut`, `diffusion`, `publics` | `status`, `diffusion`, `public` | publiable, canal, cibles |
| `date`, `publie_le` | `date`, plus ancienne date de `published` | date prévue, date de publication |
| `visuel_url`, `lien`, `liens`, `lieu` | `visual.url` (https), `home_url`, `links`, `place` | visuel, page d'arrivée, liens, lieu |

Jamais envoyés : `checks`, `notes`, `missing`, `leader(s)`, `validated_by`, `channels.*.script`, décisions et retours de
l'outil de validation.

**Sur le site** : public = diffusion `public` (sauf si le seul public visé est « Membres de Trois-Tiers ») ;
adhérent·es (N2) = aussi la diffusion `whatsapp` et les posts réservés aux membres. Affiché quand le post est publié,
ou à partir de sa date prévue.

### `opportunites` (depuis `com_opportunites`)

Seulement les `kind` `appel` et `evenement_externe` (pas les contacts, médias, financeurs, groupes relais, discussions).

| Champ | Depuis |
| --- | --- |
| `id`, `maj_le`, `provenance` | `id`, `updated_at` |
| `nom`, `court`, `url`, `plateforme` | `name`, `court`, `url`, `platform` |
| `type`, `statut`, `axe` | `kind`, `status`, `axe` |
| `echeance`, `echeance_libelle` | `fenetre`, `fenetre_label` |

Jamais envoyés : `impact`, `effort_*`, `part_agent`, `score_*`, quadrant, `rapprochement`, `premier_pas`,
`agent_action`, `suggested_action`, `meta/opp_*`. La matrice reste l'outil de l'équipe, dans l'artefact.

**Sur le site** : les ouvertes (`new`, `explore`, `kept`, échéance non dépassée) pour les adhérent·es ; le public ne
voit que leur nombre.

### `fiches` (depuis `com_arcs` partagées)

Seulement les fiches au `share_status` `partage` : `id`, `maj_le`, `provenance`, `titre`, `resume`, `lien`
(`knowledge_url`), `pdf` (`pdf_url`). Publiques sur le site (Actualités › Capitalisation).
