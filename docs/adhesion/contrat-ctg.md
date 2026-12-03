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
(relit le profil puis `/membre?adhesion=bienvenue`) et `/membre?onglet=compte`. Interrupteur `ONBOARDING_CTG` : allumé, le
bouton de `/adherer` y mène ; éteint, `/adherer` paie depuis le site (section 3).

Jetons d'accès : la page « Rejoindre » les active elle-même avec `?siege=<jeton>` (connexion ou compte, puis « qui je
représente » pour un siège offert). Interrupteur allumé, `/code?c=<jeton>` et le formulaire de `/code` y renvoient ;
éteint, `/code` active le jeton par `guild-membership-redeem` et, pour un siège « tiers » sans appartenance validée,
renvoie vers « Rejoindre » pour dire quel lieu on représente.

## 3. Paiement direct (`guild-euro-checkout`)

Le site envoie `{ guild_id, plan_code, seats_tiers, return_url }` (sa propre adhésion plus les sièges offerts ; payer au
nom d'une entité se fait sur la page « Rejoindre »), et en plus :

- `auto_renew: true` seulement si la personne a coché « Autoriser le renouvellement automatique » (jamais coché d'avance) ;
- `solidarity_code` si elle en saisit un ;
- `preview: true` pour « Voir le montant » (`/adherer/apercu`) : `{ amount_cents, renewal_cents, currency }`, rien de réservé.

Erreurs lues dans le champ `code` : `solidarity_invalid`, `solidarity_exhausted`, `already_member`, `invalid_quantity`,
`own_seat_needed`, `referent_exists`, `has_seats`. **Le code de la formule par siège réglée sur ChangeTheGame (formule
« Adhésion », 100 € par personne et par an) doit être `adhesion`**, celui de `communaute.yaml` (`correspondances_ctg.choix`) ;
`adherent` est aussi reconnu comme profil.

## 5. En suspens côté ChangeTheGame (session du 3/12)

- Comment chaque guilde définit ses badges d'appartenance (catégories par nature, nom, couleur) : si `appartenances` gagne
  une catégorie, le site l'affichera à la place de la nature.
- Recommandation de CTG, déjà suivie par le site : un badge d'appartenance ne donne aucun niveau d'accès.
- Ordre de fusion des PR CTG 43 → 52 ; Lovable applique la migration `20261211090000_member_seat_profile.sql` avant la
  fonction `guild-member-profile` (sinon les trois champs restent `null`, sans effet sur le site).

## 4. Côté site

`src/lib/ctg.ts` (`adhesionDuProfil`, `apercuCotisation`), `src/lib/rejoindre.ts`, `src/lib/appartenances.ts`,
`src/lib/demande-adhesion.ts`, `src/lib/base.ts` (`recopierAdhesion`). Base : migration
`20261203140000_adhesion_simplifiee.sql` (table `appartenances`, `personnes.payeur`, `recopier_adhesion`, profil
`adherent` → badge « Adhérent ») ; tests `supabase/tests/adhesion_simplifiee.sql`, `tests/adhesion.test.ts`.
