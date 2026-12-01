# Version d'essai en ligne (pour l'équipe)

Décision de PA du 1er décembre 2026 (option A) : le site tourne sur Render, à une adresse en `onrender.com`, protégée par
un mot de passe partagé, pour que l'équipe le parcoure avant la mise en ligne de troistiers.space.

- **Coût** : plan Starter de Render (environ 7 $ par mois) + disque de 1 Go (environ 0,25 $ par mois). Le plan gratuit
  s'endort après 15 minutes et met une minute à se réveiller : déconseillé pour une démonstration.
- **Région** : Francfort (Union européenne).
- **Mise à jour** : automatique à chaque fusion sur `phase1/squelette-astro`.
- **Données réelles** : connexion par les vrais comptes ChangeTheGame, base Trois-Tiers de production, Space2 réel.
  Chacun·e voit ce que ses badges lui permettent, comme sur le futur site.
- **Robots** : indexation fermée (`INDEXATION_OUVERTE=false`) et mot de passe sur toutes les pages, sauf `/sante`.

## Mise en place (une fois, environ 15 minutes)

1. Se connecter à Render (le même compte que Space2).
2. **New > Blueprint**, choisir le dépôt `paklein1186/troistiers-site` (si Render ne le voit pas : « Configure GitHub »
   et lui donner accès à ce dépôt), branche `phase1/squelette-astro`. Render lit `render.yaml`.
3. Render demande les valeurs marquées `sync: false`. Les recopier depuis le fichier `.env` du Mac (jamais dans une
   conversation) :
   | Variable | Valeur |
   | --- | --- |
   | `ESSAI_MOT_DE_PASSE` | un mot de passe à choisir, à donner à l'équipe |
   | `SITE_URL` | `https://troistiers-essai.onrender.com` (ou l'adresse que Render affiche si ce nom est pris) |
   | `CTG_REDIRECT_URI` | la même adresse suivie de `/auth/callback` |
   | `SPACE2_API_URL`, `SPACE2_API_SECRET` | comme dans `.env` |
   | `TT_BASE_URL`, `TT_BASE_SERVICE_KEY` | comme dans `.env` |
4. **Apply**. La première construction prend 3 à 5 minutes. Si Render a dû choisir une autre adresse, corriger
   `SITE_URL` et `CTG_REDIRECT_URI` dans « Environment » (le site redémarre seul).
5. Ouvrir l'adresse, donner le mot de passe (n'importe quel nom d'utilisateur), puis « Se connecter avec
   ChangeTheGame ». Le site s'enregistre seul auprès de ChangeTheGame pour cette adresse, comme en local.

## Partager avec l'équipe

Envoyer l'adresse et le mot de passe dans un canal privé de l'équipe (pas dans la communauté WhatsApp). Chacun·e se
connecte avec son propre compte ChangeTheGame. Pour voir l'espace Coordination, le rôle d'équipe ou d'administrateur
doit être donné dans la guilde sur ChangeTheGame.

## Ce qui ne marche pas sur l'essai (volontairement)

- **Paiements** : ne pas tester l'adhésion ici. L'adresse d'essai n'est pas dans `GUILD_CHECKOUT_RETURN_ORIGINS` de
  ChangeTheGame : Stripe renverrait sur ChangeTheGame.
- **Synchronisation automatique du Pilote 3/3** : le fichier d'export est sur le Drive du Mac. Les données déjà dans la
  base s'affichent ; le dépôt manuel reste possible.
- **Publication automatique des quêtes** : fermée (`CTG_PUBLICATION_AUTO=false`).

## Arrêter l'essai

Render > le service `troistiers-essai` > Settings > **Suspend** (plus rien n'est facturé pour le service) ou
**Delete**. Le jour de la mise en ligne, le même service peut devenir troistiers.space : enlever
`ESSAI_MOT_DE_PASSE`, régler `SITE_URL`, `CTG_REDIRECT_URI`, `INDEXATION_OUVERTE=true` et le domaine.
