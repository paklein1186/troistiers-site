# Version d'essai en ligne (pour l'équipe)

Décision de PA du 1er décembre 2026 (option A), hébergement choisi le 2/12 : **Infomaniak, Hébergement Web** (Suisse),
en site Node.js, à l'adresse `essai.troistiers.space`, protégée par un mot de passe partagé.

- **Données réelles** : connexion par les vrais comptes ChangeTheGame, base Trois-Tiers de production, Space2 réel.
  Chacun·e voit ce que ses badges lui permettent, comme sur le futur site.
- **Robots** : indexation fermée et mot de passe sur toutes les pages, sauf `/sante`.

## Mise en place (une fois)

1. **Manager > Hébergement Web 1 > Ajouter un site** : choisir un site **Node.js**, sur le sous-domaine
   `essai.troistiers.space` (si le domaine n'est pas géré chez Infomaniak : ajouter chez son gestionnaire l'enregistrement
   DNS qu'Infomaniak indique). Version de Node : **22**. Activer le certificat SSL (Let's Encrypt).
2. **FTP / SSH > Ajouter un utilisateur** (SSH), puis se connecter en SSH depuis le Mac (Terminal).
3. Clé de lecture du dépôt (le dépôt est privé) :
   ```sh
   ssh-keygen -t ed25519 -N "" -f ~/.ssh/troistiers_site
   cat ~/.ssh/troistiers_site.pub
   ```
   La ligne affichée (clé **publique**, pas un secret) s'ajoute au dépôt GitHub comme « Deploy key » en lecture seule.
   Puis :
   ```sh
   printf 'Host github.com\n  IdentityFile ~/.ssh/troistiers_site\n' >> ~/.ssh/config
   ```
4. Dans le dossier du site (celui que le Manager indique), récupérer le code :
   ```sh
   git clone -b phase1/squelette-astro git@github.com:paklein1186/troistiers-site.git .
   ```
5. Créer le fichier `.env` sur le serveur (`nano .env`), en recopiant les valeurs du `.env` du Mac — jamais dans une
   conversation :
   ```
   SESSION_SECRET=<une nouvelle chaîne au hasard, 40 caractères ou plus>
   ESSAI_MOT_DE_PASSE=<mot de passe donné à l'équipe>
   HOST=0.0.0.0
   MODE_DEMO=false
   SITE_URL=https://essai.troistiers.space
   CTG_REDIRECT_URI=https://essai.troistiers.space/auth/callback
   CTG_ISSUER=https://anzeimppqytonfxrnqxp.supabase.co/auth/v1
   CTG_GUILD_ID=4964c699-4684-43a9-b508-cee21c77e24e
   SPACE2_API_URL=…            (comme sur le Mac)
   SPACE2_API_SECRET=…         (comme sur le Mac)
   TT_BASE_URL=…               (comme sur le Mac)
   TT_BASE_SERVICE_KEY=…       (comme sur le Mac)
   INDEXATION_OUVERTE=false
   CTG_PUBLICATION_AUTO=false
   ```
   Ne pas mettre `PORT` : Infomaniak le donne lui-même.
6. Construire : `scripts/mettre-a-jour-essai.sh`.
7. Dans le Manager, réglages Node.js du site :
   - commande de construction : `npm ci && npm run build` ;
   - commande d'exécution : `node --env-file=.env dist/server/entry.mjs` ;
   - port : celui que propose le Manager (le site lit la variable `PORT`).
   Puis **Redémarrer**. En cas d'erreur : la console du site dans le Manager.
8. Ouvrir https://essai.troistiers.space, donner le mot de passe (n'importe quel nom d'utilisateur), puis « Se connecter
   avec ChangeTheGame ». Le site s'enregistre seul auprès de ChangeTheGame pour cette adresse.

## Mettre à jour

En SSH : `scripts/mettre-a-jour-essai.sh`, puis **Redémarrer** dans le Manager.

## Partager avec l'équipe

Envoyer l'adresse et le mot de passe dans un canal privé de l'équipe (pas dans la communauté WhatsApp). Chacun·e se
connecte avec son propre compte ChangeTheGame. Pour l'espace Coordination : rôle d'équipe ou d'administrateur dans la
guilde sur ChangeTheGame.

## Ce qui ne marche pas sur l'essai (volontairement)

- **Paiements** : l'adresse d'essai n'est pas dans `GUILD_CHECKOUT_RETURN_ORIGINS` de ChangeTheGame ; ne pas tester
  l'adhésion ici.
- **Synchronisation automatique du Pilote 3/3** : le fichier d'export est sur le Drive du Mac. Les données déjà dans la
  base s'affichent ; le dépôt manuel reste possible.
- **Publication automatique des quêtes** : fermée.

## Le jour de la mise en ligne

Le même site peut devenir troistiers.space : enlever `ESSAI_MOT_DE_PASSE`, changer `SITE_URL` et `CTG_REDIRECT_URI`,
`INDEXATION_OUVERTE=true`, et faire pointer le domaine (Odoo garde alors une autre adresse).
