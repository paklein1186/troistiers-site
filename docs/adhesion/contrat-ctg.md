# Adhésion simplifiée : ce que le site lit de ChangeTheGame

Décision de PA du 3/12/2026 : une seule adhésion, 100 € par personne et par an ; une entité peut payer des sièges pour
plusieurs personnes. Handbook : https://claude.ai/artifact/4MWn7P7p18FJviZvAUkeu8 ; spec ChangeTheGame :
https://claude.ai/artifact/DKKX2iPNhWG4WNpyQry1pw. **Contrat publié par ChangeTheGame dans changethegame#52**
(`docs/adhesions-sieges.md` de ce dépôt-là, section « Lecture par le site de la guilde »).

ChangeTheGame est la source de vérité des adhésions, des sièges, des badges d'appartenance et des référents. Le site ne
gère rien de tout cela : il affiche, recopie dans la base Trois-Tiers et envoie vers la page « Rejoindre ».

## 1. `guild-member-profile` (GET `?guild_id=…`, jeton de la personne)

Garde ses champs d'avant et ajoute :

- `adhesion_par` : `null` sans adhésion en cours. `{ via: "siege" | "personnelle", formule, fin, se_renouvelle,
  siege: null | { destination: "membres" | "tiers", paye_par: { type: "entite", entity_type, entity_id, nom } | { type: "personne", nom } } }`.
- `appartenances` : `[{ entity_type, entity_id, nom, nature, territoire: { id, nom } | null, statut: "validee" | "en_attente",
  referent, depuis, fin }]`, dans la guilde seulement. `nature` : `lieu`, `reseau`, `collectif`, `fondation`,
  `acteur_public`, `acteur_prive`, `cooperative`, `association`, `enseignement`, `partenaire_territorial`, `autre`.
- `referent_de` : `[{ entity_type, entity_id, nom, sieges: { total, occupes, libres }, fin, se_renouvelle }]` (des nombres
  seulement, ni jetons ni noms).
- `liens.rejoindre` : `https://changethegame.xyz/rejoindre/<guilde>`.
- Ajouts du 3/12 (PR 39 à 55 de CTG, fusionnées) : chaque appartenance porte `categorie: { id, nom, couleur } | null`,
  la catégorie réglée par la guilde (pour Trois-Tiers : Lieux, Partenaires territoriaux, Structures alliées). **Elle ne
  donne aucun niveau d'accès** : le site l'affiche à la place de la nature (pastille de couleur si la couleur est un
  `#rrggbb`), et revient à la nature quand elle vaut `null`. Les `roles` portent aussi `name`, `family` (`statut`, `carte`,
  `fonction`) et `opens`, lus sans être obligatoires.
- Badges de la guilde chez CTG : `observateur`, `adherent`, `accompagnant`, `actif`, `effectif`, `source`. Les anciennes
  catégories (citoyen soutenant, membre lieu, allié, partenaire territorial…) sont devenues `adherent`. `accompagnant`
  compte comme adhérent sur le site (`compte_comme` dans `communaute.yaml`).
- Renouvellement : `guild-euro-checkout` ne renouvelle que si la demande porte `auto_renew: true` (case jamais cochée
  d'avance sur `/adherer`) ; sinon paiement unique, et CTG prévient un mois, une semaine et un jour avant la fin.

`entity_type` vaut `GUILD` ou `COMPANY` (fiches `/guilds/<id>` et `/companies/<id>`). **Les trois champs valent `null`
tant que la base de CTG n'est pas à jour : le site les traite comme « inconnu », jamais comme « pas adhérent »** (le
badge Adhérent se lit toujours dans `membership`). Rien n'est affiché ni recopié à la place d'un champ inconnu ; une
liste reçue, même vide, remplace ce qui était recopié.

Un lieu n'a pas d'identifiant Space2 dans ce contrat : son badge mène à sa fiche sur le site seulement si un lieu Space2
porte exactement le même nom (accents, majuscules et ponctuation mis à part), sinon à sa guilde sur ChangeTheGame.

## 2. Page « Rejoindre »

`liens.rejoindre` (ou `<CTG>/rejoindre/<guilde>` sans profil), avec `?retour=<page du site>`. Accepté seulement en https,
sur le site de la guilde, un site ajouté par ses admins, ou un de leurs sous-domaines. Retours utilisés : `/adherer/retour?onboarding=1`
(relit le profil puis `/membre?adhesion=bienvenue`) et `/membre?onglet=compte`. Le bouton de `/adherer` y mène
toujours (point 2 de l'audit du 3/12 : le site ne fait plus payer lui-même).

Jetons d'accès : la page « Rejoindre » les active elle-même avec `?siege=<jeton>` (connexion ou compte, puis « qui je
représente » pour un siège offert). `/code?c=<jeton>` et le formulaire de `/code` y renvoient ; le site n'appelle plus
`guild-membership-redeem`.

## 3. Prix de l'adhésion

Jamais écrit dans le site. `/adherer` lit les formules actives de la guilde (`guild_membership_plans`, lisibles par tous
chez CTG) avec la clé publique Supabase de CTG (`CTG_CLE_PUBLIQUE`, pas secrète) : la formule par siège (`per_seat`),
sinon le code `adhesion` ou `adherent` ; montant `base_amount_cents`, période `billing_interval`. Gardé 30 minutes. Sans
clé ou si CTG ne répond pas : « Le montant s'affiche sur ChangeTheGame, avant de payer ».

Renouvellement (sur CTG) : `guild-euro-checkout` ne renouvelle que si la demande porte `auto_renew: true` ; sinon paiement
unique, et CTG prévient un mois, une semaine et un jour avant la fin.

## 4. Côté site

`src/lib/ctg.ts` (`adhesionDuProfil`), `src/lib/rejoindre.ts`, `src/lib/prix-ctg.ts`, `src/lib/appartenances.ts`,
`src/lib/base.ts` (`recopierAdhesion`). Base : migration
`20261203140000_adhesion_simplifiee.sql` (table `appartenances`, `personnes.payeur`, `recopier_adhesion`, profil
`adherent` → badge « Adhérent ») ; tests `supabase/tests/adhesion_simplifiee.sql`, `tests/adhesion.test.ts`.
