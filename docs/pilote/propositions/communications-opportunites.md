# Proposition : communications, opportunités et fiches dans l'export (contrat 1.2)

- **Identifiants** : `communications`, `opportunites`
- **Demandée par** : PA, Trois-Tiers     **Date** : 2026-12-01     **Décision** : option A (acceptée par PA le 1/12)

> Fiche à transmettre à la session de l'artefact Pilote 3/3. Le site est prêt à recevoir ces données (PR de la branche
> `pilote/communications`) ; il suffit que l'export les contienne.

## Ce que ça apporte
Les nouvelles du réseau (posts validés ou publiés) apparaissent sur l'accueil de troistiers.space et dans une rubrique
Actualités qui s'adapte à l'adhésion ; les adhérent·es retrouvent les appels à projets ouverts repérés par l'équipe ; les
fiches de capitalisation partagées sont en accès libre. L'équipe ne recopie rien : l'export du Pilote suffit.

## Changement du schéma
- Version du contrat : 1.1 → **1.2** (`schema_version: "1.2"`)
- Trois clés facultatives à la racine de l'export : `communications`, `opportunites`, `fiches`.
- Détail des champs et règles de filtrage : `docs/pilote/contrat-donnees.md`, section « Version 1.2 » ;
  schéma technique : `schemas/pilote-v1.json` (`$defs.communication`, `$defs.opportunite`, `$defs.fiche`).
- **Filtrer côté artefact** (ne jamais envoyer) :
  - posts : `status` hors `validated` / `scheduled` / `published`, `diffusion: "interne"`, `sensitive: true` ; et jamais
    `checks`, `notes`, `missing`, leaders, scripts, décisions ;
  - opportunités : `kind` autre que `appel` / `evenement_externe` ; et jamais la notation, le rapprochement, le premier pas ;
  - fiches : `share_status` autre que `partage`.
- Un objet qui sort du filtre (post repassé en interne, opportunité changée de type, fiche dé-partagée) est renvoyé
  **une fois** avec `supprime: true` pour que le site le retire.
- Taille : ces collections passent **avant** le journal et les propositions dans l'ordre d'allègement (elles sont petites).

Exemple (données inventées) :

```json
{
  "schema_version": "1.2",
  "communications": [{
    "id": "cp-20261126-52", "maj_le": "2026-11-26T10:12:00Z", "provenance": "artefact", "supprime": false,
    "titre": "Portes ouvertes au tiers-lieu de la gare", "texte": "Samedi, le lieu ouvre ses portes…", "resume": "Visite et repas partagé.",
    "ligne": "portes_ouvertes", "statut": "published", "diffusion": "public", "publics": ["Grand public", "Lieux du réseau"],
    "date": "2026-11-28", "publie_le": "2026-11-28T08:00:00Z", "visuel_url": "https://exemple.org/visuel.jpg",
    "lien": "https://exemple.org/portes-ouvertes", "liens": [{"url": "https://exemple.org/plan", "label": "Plan d'accès"}],
    "lieu": {"nom": "Tiers-lieu de la gare", "url": "https://exemple.org"}
  }],
  "opportunites": [{
    "id": "op-17", "maj_le": "2026-11-25T09:00:00Z", "provenance": "artefact", "supprime": false,
    "nom": "Appel « Tiers-lieux ruraux »", "court": "Soutien à l'investissement des lieux en milieu rural.",
    "url": "https://exemple.org/appel", "plateforme": "Région", "type": "appel", "statut": "kept", "axe": "rural",
    "echeance": "2027-02-15", "echeance_libelle": "mi-février"
  }],
  "fiches": [{
    "id": "arc-4", "maj_le": "2026-11-20T15:00:00Z", "provenance": "artefact", "supprime": false,
    "titre": "La philosophie de la jachère", "resume": "Ce que la mise au repos apprend aux collectifs.",
    "lien": "https://exemple.org/fiche", "pdf": null
  }]
}
```

## Rendu sur le site
Accueil : « Dernières nouvelles » (3 cartes). Rubrique **Actualités** : Nouvelles du réseau (filtres par catégorie, page
par nouvelle), Appels et opportunités (adhérent·es), Capitalisation. Espace membre : nombre d'appels ouverts sur l'accueil.

## Qui le voit (gradient)
- Nouvelles en diffusion publique : **N0 public**. Messages aux membres (WhatsApp, public « Membres de Trois-Tiers ») : **N2**.
- Appels et opportunités : **N2** (le public ne voit que leur nombre).
- Fiches partagées : **N0**.
- Données sensibles : aucune ne part (filtre ci-dessus).

## Pour les autres communautés
- Valeur par défaut : désactivée (`pilote.fonctions.communications`, `pilote.fonctions.opportunites`).
- Pour l'activer : un Pilote dont l'export suit le contrat 1.2.
