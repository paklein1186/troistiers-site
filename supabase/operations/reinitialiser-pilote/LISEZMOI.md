# Remettre à zéro l'import du Pilote 3/3

Décision de PA du 8/12 (option C) : effacer la copie du Pilote 3/3 dans la base Trois-Tiers et la réimporter de zéro,
pour vérifier que chaque champ arrive au bon endroit avant de relier les personnes (onglet Identités).

À lancer dans le **SQL Editor** de Supabase (base Trois-Tiers), un fichier à la fois, dans l'ordre.

| Fichier | Ce qu'il fait | Modifie la base ? |
| --- | --- | --- |
| `1-inventaire.sql` | Compte ce qui sera effacé, perdu, détaché ou gardé | Non |
| `2-sauvegarder-et-effacer.sql` | Copie tout dans le schéma `sauvegarde_pilote_33`, puis efface la copie du Pilote 3/3 | Oui |
| *(sur le site)* | Coordination › Pilote 3/3 › **Synchroniser** : réimport complet depuis le dernier export | Oui |
| `3-restaurer.sql` | **Seulement pour revenir en arrière** : efface le réimport et remet l'état d'avant, à l'identique | Oui |
| `4-supprimer-sauvegarde.sql` | Supprime la sauvegarde, une fois le réimport vérifié (plus de retour possible) | Oui |

## Ce qui est effacé puis recréé par le réimport
Le projet racine « Pilote 3/3 », ses missions, leurs tâches et sous-tâches, l'historique, les suppressions signalées et
les compléments d'affichage. Les missions reviennent avec **de nouveaux identifiants** : les adresses
`/membre/projets/<id>` et `/projets/<id>` changent.

## Ce qui est perdu après le réimport (mais gardé dans la sauvegarde)
Tout ce que le site avait ajouté sur ces projets : résumés publics et enjeux validés, liens vers les quêtes
ChangeTheGame, badges posés sur les projets (référent, équipe), retours en file, entités liées (lieu, financeur),
nouvelles de quête, besoins, heures. Les chantiers qui pointaient vers ces projets sont détachés (pas effacés).

## Ce qui est gardé
Les codes de personnes du Pilote et les décisions de l'onglet Identités, les familles corrigées à la main,
tous les autres projets de la base, le journal.

## Garde-fous
- Une seule transaction : si une étape échoue, rien n'est effacé.
- Le script 2 refuse de tourner deux fois (la sauvegarde existante n'est jamais écrasée), et refuse si une table
  liée aux projets lui est inconnue.
- Testé le 8/12 sur la base de test : effacement, réimport, puis retour en arrière identique à l'état de départ.
