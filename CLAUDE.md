# Site Trois-Tiers — consignes pour Claude Code

Tu travailles avec Pierre-Alexandre Klein (PA), qui dirige Trois-Tiers (ASBL belge, réseau et
communauté apprenante de tiers-lieux) et Poiethic (studio qui porte ChangeTheGame et Space2).
Réponds en français, simplement : PA n'est pas développeur, il décide de la stratégie.

## Règles

- **Les choix stratégiques reviennent à PA.** Quand une décision touche au modèle (accès, prix, données,
  propriété, hébergement), présente 2 ou 3 options avec leurs conséquences et attends sa réponse.
  Les choix purement techniques et réversibles, tu les prends et tu les signales en une ligne.
- **Jamais de secret dans un dépôt ni dans la conversation** : clés Stripe secrètes, clés Supabase
  service_role, secrets de webhook vont dans `.env` (non versionné) ou dans les secrets Supabase/Lovable.
  La clé Stripe *publiable* peut être exposée.
- **Travaille sur des branches et ouvre des PR.** Sur `changethegame`, `main` est synchronisé avec Lovable
  et déployé en production : ne pousse jamais directement sur `main`, et préviens PA de ce qu'une fusion
  change en production.
- **Mode test Stripe uniquement** (clés `sk_test_…`, carte `4242 4242 4242 4242`) tant que PA n'a pas dit autrement.
- **Ne touche pas aux vraies données des membres** de ChangeTheGame pour tester : comptes de test, ou le
  propre compte de PA s'il le propose.
- Avance par petits morceaux testés. Trois signaux déclenchent un point avec PA : quelque chose marche et
  mérite d'être montré ; un blocage imprévu ; une décision qu'on ne veut pas prendre seul.

## Ce qui est décidé (19/11/2026)

- **Un seul site, troistiers.space** : partie publique, espace membre, administration. Astro + petit serveur Node,
  rendu côté serveur, recopiable sur le Mac mini et sur un serveur en ligne.
- **ChangeTheGame est la source de vérité** des comptes, adhésions, badges et cotisations. Connexion unique via
  le serveur OAuth 2.1 de Supabase de CTG. Odoo n'est plus utilisé pour les membres.
- **Deux portes d'entrée, un seul compte** : adhérer sur le site, ou rejoindre la guilde Trois-Tiers sur CTG.
  Rejoindre sans cotiser = **observateur**.
- **Cotisations en euros** sur un compte Stripe **au nom de Trois-Tiers**, piloté par CTG (pas de Coins).
- **Membranes décrites comme des données** dans `communaute.yaml` (profils, badges, espaces, niveaux d'accès).
  Aucune règle d'accès codée en dur. Le même format servira au futur configurateur de communauté apprenante
  (porté par ChangeTheGame et le futur studio, pas par l'ASBL).
- Badges dynamiques : `adherent` (cotisation, 12 mois), `actif` (le temps d'une mission, avec portée projet ou
  territoire), `effectif` (gouvernance), `equipe`, `administrateur`.
- **Adhérer sans candidature** (19/11) : qui paie devient adhérent ; la guilde CTG ne demande plus de candidature
  avant paiement (`requires_application_before_payment = false`, entrée ouverte) ; l'équipe peut retirer après coup.
- Payer pour d'autres : remplacé le 3/12 par les **sièges** et les **jetons d'accès** (section « Adhésion simplifiée »).
- Données des Pilotes : dans une base qui filtre selon badges et étiquettes ; les artefacts ne sont que des vues.
- Captation automatique : restructurer d'abord les droits du Drive ; WhatsApp et Zoom hors périmètre au départ.

## Adhésion simplifiée (3/12)

Décision de PA du 3/12/2026 (après-midi, avec Yann) : **les packs et les profils de paiement disparaissent**. Elle
remplace ce qui concernait les profils de cotisation (phase 2), les codes d'adhésion (phase 3), les packs du matin du
3/12 et les formules cumulables (niveaux de guilde du 28/11) pour les nouvelles adhésions. Handbook :
https://claude.ai/artifact/4MWn7P7p18FJviZvAUkeu8 ; spec ChangeTheGame : https://claude.ai/artifact/DKKX2iPNhWG4WNpyQry1pw.

- **Une seule formule : 100 € par personne et par an** (formule CTG `adherent`, profil du site `adherent`). Statuts :
  **observateur** (gratuit), **adhérent**, **effectif** (sur demande, acté par l'AG).
- **Une entité peut payer pour plusieurs personnes** (entreprise, lieu, GAL, fondation, commune, ONG, réseau) : elle
  achète des **sièges** ; chaque siège donne un **jeton d'accès** (les anciens codes d'adhésion, toujours valables).
- **Le référent** commande au nom de l'entité ; il occupe un siège, sauf s'il est déjà adhérent à titre personnel.
  S'il quitte l'organisation, son rôle est transmis à une autre personne de l'entité. Les sièges appartiennent à l'entité.
- **Destination des sièges**, choisie à la commande : membres de l'entité → badge de l'entité ; tiers (un GAL qui offre
  des sièges à des lieux) → la personne reçoit le badge de son propre lieu, pas celui du payeur.
- **Badges d'appartenance** : ils portent le nom de l'entité (lieu, organisation, réseau, partenaire territorial, acteur
  public ou privé) et renvoient à sa fiche. Ils n'ouvrent aucun droit : les **cartes d'accès** (badges de projet, de
  groupe de travail, du bureau AMO) restent telles quelles (lot 2, gradient N0 à N5).
- **L'offre de services est séparée de l'adhésion** : autodiagnostic gratuit, diagnostic accompagné, scan de territoire,
  accompagnement, expéditions, questions supplémentaires à la bibliothèque ; prépayable en bons.
- **L'onboarding vit dans ChangeTheGame** (espace « Je veux rejoindre Trois-Tiers ») ; CTG reste la source de vérité des
  adhésions, des sièges et des badges d'appartenance (une autre session y travaille).
- Vocabulaire : « adhésion », « siège », « jeton d'accès », « badge d'appartenance » (plus « pack », « place »,
  « profil de cotisation »). Les anciens profils et formules restent dans `communaute.yaml` pour les adhésions en cours,
  sans être vendus.

Côté site (branche `adhesion/simplifiee`, PR #86), **sur le contrat de changethegame#52** (`docs/adhesion/contrat-ctg.md`) :
`guild-member-profile` renvoie `adhesion_par`, `appartenances`, `referent_de`, `liens.rejoindre` ; ces champs valent `null`
tant que la base de CTG n'est pas à jour : **inconnu, jamais « pas adhérent »** (le badge Adhérent se lit dans
`membership`). Le site ne gère ni sièges, ni badges, ni référents : il affiche et envoie vers `liens.rejoindre?retour=`
(https, site de la guilde ou sous-domaine). **Audit du 3/12 (une PR par point)** : `/adherer` = une seule carte, prix lu chez
CTG (`src/lib/prix-ctg.ts`, formules actives lues avec `CTG_CLE_PUBLIQUE`, jamais écrit dans le site), bouton vers « Rejoindre »
(retour `/adherer/retour?onboarding=1`) ; le site ne fait plus payer l'adhésion lui-même (plus de `payer`, `apercu`, `choix`,
`cotisation`, formules cumulables) ; questions fréquentes du handbook (`data/contenu.yaml` `adhesion`). `/code` = arrivée d'un
jeton d'accès, toujours renvoyé vers « Rejoindre » `?siege=<jeton>`. **Profils réduits** (point 3) à `public`, `observateur`, `adherent`, `equipe`,
déduits des badges (badge Adhérent valable → `adherent`), jamais de la formule ; plus de `correspondances_ctg` ; badges en
familles `statut` / `carte` / `fonction` ; Financeur et Administrateur = badges de fonction (un badge « aucun » ferme un espace :
Financeur et OA) ; outils AMO ouverts par la carte `accompagnant` (qui compte comme adhérent, `compte_comme`). `/membre` : adhésion (siège ou personnelle, échéance, renouvellement,
qui paie), badges d'appartenance cliquables (lieu → fiche Space2 du site si le nom correspond, sinon guilde CTG ;
organisation → fiche CTG), « Les sièges de [entité] » (total, occupés, libres). `/services` (`data/contenu.yaml`
`services`, prix inconnus « à préciser », pas de paiement). Base : `appartenances`, `personnes.payeur`, `recopier_adhesion`
(migration `20261203140000_adhesion_simplifiee.sql`).

**Audit du 3/12, suite (PR empilées, à fusionner dans l'ordre)** : #88 case de renouvellement ; #89 carte Accompagnant ; #86 → #90 (point 2)
→ #91 (point 3) → #92 (point 4, base : Adhérent seul statut payant, Citoyen/Sympathisant/Lieu/Allié/Partenaire archivés et convertis,
Accompagnant = carte contextuelle, N3 = contributeurs et Financeur ; **migration à n'appliquer qu'avec l'accord de PA**, retour en
arrière dans `supabase/rollbacks/`) → #93 (point 5, Mon adhésion) → #94 (point 6 : `/membre/demander/carte-accompagnant` et
`/effectif`, demandes dans la boîte de la coordination, migration `20261203170000_demandes_badges.sql` ; observateur : une question
d'essai par mois, niveau `resume` de `bibliotheque` ; fiches de capitalisation à moitié floutées, espace `capitalisation`) → #95
(point 7, vocabulaire). **Pas fait : « Lieux à soutenir » limité aux lieux adhérents** (il faut une lecture CTG des appartenances
« Lieux » de la guilde, et une décision de PA sur ce qui devient public).

## Dépôts et état

| Dépôt | Rôle | État |
| --- | --- | --- |
| `paklein1186/troistiers-site` (ce dépôt) | Site Astro | Branche `phase1/squelette-astro` : squelette, membranes, accès testés, mode démo ; **connexion CTG validée de bout en bout le 19/11** (compte de PA, en local) |
| `paklein1186/changethegame` (ex-questhub101) | Plateforme CTG (Lovable, React/Vite, Supabase) | PR #10, #11 et #12 fusionnées ; fonctions et migrations en production (vérifié le 19/11) |
| `paklein1186/space2` | Lieux, carte, RAG, observatoire (Python, FastAPI sur Render) | Lecture seule pour l'instant ; `GET /lieux` avec en-tête `X-Webhook-Secret` |

Dans ChangeTheGame, déjà en place (PR #10 et #11) :
- migration `20261119150000_guild_euro_membership.sql` : correctif de sécurité des adhésions (un membre ne peut
  plus se déclarer payé), formules en euros par guilde (`guild_membership_plans`), badges datés
  (`entity_member_roles.expires_at`, `scope_type`, `scope_id`, `entity_roles.code`) ;
- migration `20261119170000_guild_membership_plan_details.sql` : description et avantages des formules ;
- fonctions `guild-euro-checkout`, `guild-euro-confirm`, `guild-euro-webhook`, `_shared/guild-euro-membership.ts` ;
- carte « Cotisation » et réglage « Cotisation en euros (Stripe) » dans Membership & Contributions ;
- mode d'emploi : `docs/trois-tiers/cotisations-euros.md` du dépôt changethegame.
- Secrets côté CTG : `STRIPE_SECRET_KEY_GUILD` (posée), `STRIPE_WEBHOOK_SECRET_GUILD`, `GUILD_CHECKOUT_RETURN_ORIGINS`.
- Webhook Stripe : `https://anzeimppqytonfxrnqxp.supabase.co/functions/v1/guild-euro-webhook?account=GUILD`.

Brouillons Lovable : base de test isolée, mais backend protégé par la connexion Lovable (Stripe et ce site ne
peuvent pas l'appeler depuis un serveur) ; un brouillon ne reçoit `main` qu'avec « Mettre à jour ».

## Phase 1 : connexion unique (validée le 19/11/2026)

Guilde Trois-Tiers sur CTG : `CTG_GUILD_ID=4964c699-4684-43a9-b508-cee21c77e24e`.
`guild-member-profile` vérifiée avec un compte de test (membre sans cotisation → observateur) puis avec le
compte de PA via le site. Piège rencontré : une ligne vide dans `.env` (`CTG_FUNCTIONS_URL=`) était prise
comme valeur ; corrigé, une variable vide compte maintenant comme absente.

Test de la phase 1 : **un membre inscrit sur le site ou sur ChangeTheGame retrouve les mêmes accès**.

1. PR #12 de changethegame fusionnée, `guild-member-profile` déployée.
2. Ici : `cp .env.example .env`, remplir `SESSION_SECRET`, `CTG_GUILD_ID` (guilde Trois-Tiers en production),
   `MODE_DEMO=false` ; `npm install` ; `npm run dev`.
3. Ouvrir `http://localhost:4321/connexion` → « Se connecter avec ChangeTheGame ». Le site s'enregistre seul
   auprès de CTG (enregistrement dynamique) et garde `.ctg-client.json`. Si l'enregistrement est refusé,
   chercher comment déclarer une application OAuth dans Lovable Cloud / Supabase et renseigner `CTG_CLIENT_ID`.
4. Vérifier sur `/membre` le profil et les badges reçus (administrateur → équipe ; cotisation → profil de la
   formule + badge adhérent ; membre sans cotisation → observateur).
5. Tester ensuite le paiement : Stripe CLI (`stripe listen --forward-to …`) pour relayer les webhooks en local.

## Phase 2 : bouton « Adhérer » (branche `phase2/adherer`, codé et testé hors ligne le 19/11 ; cartes par profil remplacées le 3/12, voir « Adhésion simplifiée »)

- `/adherer` : une carte par profil ; formules et quantités lues dans `communaute.yaml`
  (`correspondances_ctg.choix`) ; le site n'envoie jamais de montant, CTG le recalcule.
- `POST /adherer/payer` → `guild-euro-checkout` avec le jeton CTG de la personne → page Stripe.
  Pas connecté : passage par la connexion CTG puis retour sur `/adherer`.
- `/adherer/retour` → `guild-euro-confirm`, relecture du profil, puis `/membre?adhesion=active|attente|erreur`.
- Jetons CTG gardés chiffrés (AES-256-GCM, clé tirée de `SESSION_SECRET`) dans le cookie `tt_ctg`,
  renouvelés automatiquement ; `/membre/actualiser` relit le profil sans se déconnecter.
- Reste à faire avant le test réel (côté CTG / Stripe, à faire par PA ou Lovable) :
  1. `STRIPE_SECRET_KEY_GUILD` doit être une clé **sk_test_…** ;
  2. `GUILD_CHECKOUT_RETURN_ORIGINS` doit contenir `http://localhost:4321` (sinon Stripe renvoie sur CTG) ;
  3. formules chargées pour la guilde (`docs/trois-tiers/cotisations.sql` de changethegame, guilde `4964c699-…`)
     et `euro_membership_enabled = true` ;
  4. si la guilde exige une candidature, le compte de test doit être accepté avant de payer.
- Test : compte de test (pas un vrai membre), carte `4242 4242 4242 4242`, puis vérifier le badge « Adhérent ».

## Phase 3 : codes d'adhésion (branche `phase3/codes-adhesion`, 19/11 ; devenus les jetons d'accès des sièges le 3/12)

- CTG : PR changethegame #13 (`trois-tiers/codes-adhesion`) — table `guild_membership_codes`, fonctions
  `guild-membership-redeem` et `guild-membership-codes`, codes créés à l'activation du paiement, prolongés au
  renouvellement ; bénéficiaires liés à l'abonnement du payeur (impayé/résiliation suivent). 12 tests Deno.
- Site : `/code` (saisie, lien direct `/code?c=XXXX-XXXX-XXXX`), tableau « Vos codes d'adhésion » sur `/membre`.

## Phase 4 : contenu et outils (branche `phase4/contenu`, 19/11)

- Contenu de la maquette « Trois-Tiers, le site » repris : accueil par profil (`/?profil=…`), `/communaute`,
  `/instruments`, `/projets` (+ missions, `/missions` redirige), `/lieux-a-soutenir` (Portfolio), `/trois-tiers`,
  `/ressources`, `/agenda`, `/contact`. Identité visuelle de la maquette, polices servies par le site (pas de Google Fonts).
- Textes et listes dans `data/contenu.yaml` (modifiable sans code) ; `a_completer` = affiché « à compléter », jamais inventé.
  À compléter : programme du 7/12. Partenaires (liste de PA du 1/12) : page `/partenaires` (Trois-Tiers › Partenaires), données `partenaires` de `data/contenu.yaml` (financements SPW Ruralité et Erasmus+, partenaires territoriaux, réseaux). Donnés par PA le 1/12 : siège 32 rue Léopold, 5500 Dinant ; numéro d'entreprise et TVA BE 1005.956.910 ; communauté WhatsApp (lien + QR code `public/contact/whatsapp-qr.png`) ; e-mail hello@troistiers.space ; réseaux (contenu.yaml `contact`) : LinkedIn (donné par PA), Facebook, Instagram, Substack (repris de l'ancien site), guilde ChangeTheGame.
- Outils de l'espace membres déclarés comme espaces `groupe: outil` dans `communaute.yaml` (lien, description, accès) :
  guilde CTG, Space2, configurateur AMO, référentiel, charte des accompagnants, cadre de coordination, Pilote 3/3,
  Pilote du pivot. Accès proposés (à confirmer par PA) : Pilotes → équipe ; outils AMO → accompagnants + équipe.
  **Le 10/12 (option B de PA)** : la rubrique devient **« Accompagnants »** (d'abord « Atelier des professionnels », renommée le 10/12 après la review d'Eveline) (outils AMO, carte Accompagnant et
  équipe seulement) ; la guilde CTG passe sur l'accueil (`groupe: membre`), les Pilotes dans l'espace coordination
  (`groupe: pilote`), l'entrée Space2 disparaît (doublon du menu).

- **Copies synchronisées d'artefacts** (décision du 19/11 : les outils restent sur claude.ai, le site en garde une
  copie derrière les badges) : `data/artefacts/` + `sources.yaml`, pages `/outils/<id>` (doc rendu en HTML,
  page HTML dans un cadre isolé). Configurateur AMO, référentiel AMO, charte des accompagnants. Procédure :
  `docs/synchro-artefacts.md`. Pilotes : restent sur claude.ai (données vivantes). Lien du « Cadre de coordination
  des missions » erroné (page étrangère « Slides ») : à fournir par PA.

## Audits du 10/12/2026 (site et espace membres)

Document : https://claude.ai/artifact/BhzGJ3fUPCjkDhWRUkQHiu (« Audit du site troistiers.space », audit du site puis de
l'espace membres). PR #156 à #165, fusionnées le 10/12, aucune migration.
- **Site** : `/projets/<id>` fermé hors vitrine ; `/trois-tiers` = la mission, `/association` = « Équipe et gouvernance »
  (1A) ; chiffres de l'accueil lus dans les données (`src/lib/chiffres-accueil.ts` : lieux de la carte, membres de la
  guilde CTG, cache 30 min, texte de repli ; 2A) ; boîte **« À traiter »** de la coordination (`FILES_A_TRAITER`,
  `/membre/coordination/a-traiter` ; 3A).
- **Espace membres** : ancres de la fiche projet vers le bon onglet (`src/lib/fiche-projet.ts`, `lienFiche`) ; fils
  d'Ariane de la coordination ; proposer un projet réservé aux membres qui cotisent.
  **4A** : la visibilité d'un projet suit **seulement le type de groupe du cadre** (bloc Diffusion en lecture seule pour la
  sensibilité) ; « À valider » en tête de la fiche, tâches repliées au-delà de 6 ouvertes.
  **5A** : ancien circuit retiré (Revue, `/membre/quetes/*`, ancienne candidature, propositions d'aide décidées sur le
  site, publication automatique). On rejoint un projet par son **cadre** ; une quête naît seulement de l'écran
  d'activation. Les fonctions SQL de l'ancien circuit restent dans la base, sans appel du site.
  **6A** : accueil observateur « Ce que l'adhésion vous ouvrirait » (`ceQueAdhesionOuvrirait`, lu dans
  `communaute.yaml`) ; plus de tuiles qui répètent le menu.
  **7A, lexique** : côté utilisateur, Space2 = « l'assistant du réseau » ou « l'entretien de présentation » (le nom reste
  dans le code) ; « Référent·e » (plus « Pilotage ») ; « Textes à valider » (plus « Brouillons ») ; « Projets » (plus
  « Projets et missions ») ; niveaux N0 à N5 dits en clair.

## Review d'Eveline et suites (10 et 11/12/2026)

PR #167 à #180, fusionnées. Migration à appliquer par PA : `20261210170000_reprise_odoo.sql` (appliquée le 10/12) ;
`20261210180000_gestes_reunions_decisions.sql` (appliquée le 10/12).
- **Review d'Eveline** (document « Review siteweb Eve_20261210 », Drive) : menu réordonné, menu replié sous 1200 px ; textes de
  l'accueil, des lieux, de l'adhésion, de la mission, du contact et d'Accompagner ; plusieurs sphères par accompagnant·e ;
  décisions de PA du 10/12 : **H9** comptes rendus Tiers à Tiers rangés dans les Savoirs, **20 % de chaque article en libre
  accès**, texte complet pour les membres (espace `savoirs`) ; « Bibliothèque » devient **« Agent Space2 »** (page publique
  `/agent-space2`, question d'essai) ; **T1** forfaits à 900 € HTVA par jour ; **L12** une seule entrée « Présenter mon lieu » ;
  **A3** « 22 lieux accompagnés » sur l'accueil ; **H4/H5** on garde « Effectif » ; **C15** inchangé ; **H6** FAQ « je paie
  deux fois ? » (dernière phrase d'Eveline). **H10 : texte d'Eveline attendu.**
- **Besoins des lieux pour les partenaires financiers** (`/lieux/besoins`, #173) : badge Partenaire financier (ex-Financeur) et
  équipe ; besoins des lieux adhérents (entretien Space2 + besoins ouverts des quêtes de leur guilde), lus à l'affichage.
- **Reprise des cotisations Odoo (option C de PA du 10/12, #169, #177, #178)** : « J'ai déjà cotisé sur l'ancien système » (pour
  soi ou une structure ; un·e adhérent·e voit « faire valoir ses sièges ») → boîte de la coordination avec les lignes Odoo qui
  ressemblent ; la coordination donne l'adhésion ou les sièges **sur CTG** (règle de l'ancien système : 100 € + 50 € par
  personne). Liste chargée par `scripts/importer-cotisations-odoo.mjs <fichier> [--a-blanc]` (xlsx ou csv d'Odoo, jamais versé
  dans le dépôt ; données de vrais membres) ; **25 lignes chargées le 10/12**. Sur le Mac, télécharger le fichier par le
  navigateur (lire le fichier dans le dossier Google Drive synchronisé bloque).
- **Réunions et décisions sur la quête** (#174) : voir « Gestes vers la quête ».
- **Rapprochement des doublons dans la salle des Champs** (#175, le pont point 3) : `src/lib/rapprochement-champs.ts` (score de
  Dice sur les mots du sujet, bonus même lieu / même commune) ; « Ressemble au projet… » présélectionné dans « Fusionner ».
- **Enregistrer son lieu sans adhérer** (demande de PA du 10/12, #179) : l'espace `nourrir_lieu` passe de `complet` à
  `resume` pour public et observateurs, avec `essai: 5` (`src/lib/entretien-essai.ts`) : un seul entretien « raconter le
  lieu », 5 réponses, sans enquêtes ni sources, puis « Adhérer pour continuer ».
- **Actualités du Pilote en service (11/12)** : la session de l'artefact envoie le **contrat 1.2** depuis le 11/12 (version
  1796946514-7be5 ; `communications`, `opportunites`, `fiches` ; retraits renvoyés 30 jours avec `supprime: true`). Premier
  export : 6 nouvelles, 12 opportunités, 1 fiche ; corrigé à la demande du site (liens de visio retirés du texte, titres
  publics, plus de rappels d'un événement passé) : 2 nouvelles, 4 retraits. **Filets de sécurité côté site** (#180,
  `src/lib/nettoyage-communication.ts`, appliqués à la lecture par `communicationsVisibles`) : toute ligne avec un lien ou un
  code de visio (Zoom, Meet, Teams…) retirée du texte, du résumé et des liens ; un titre qui ressemble à une étiquette interne
  (« · annonce du… », « · rappel J-2 », canaux entre parenthèses) remplacé par le début du résumé. **Vérifié sur la version
  d'essai le 11/12** : accueil et `/actualites` (2 nouvelles), `/actualites/opportunites` (« 9 opportunités ouvertes »),
  `/actualites/capitalisation` (1 fiche à moitié floutée).
- **La version d'essai ne lit pas le Drive** (pas de `PILOTE_33_EXPORT` chez Infomaniak) : pour la mettre à jour, déposer
  `pilote-33-export.json` (dossier Drive « Synchro site ») sur `/membre/pilotes/pilote-33`, onglet « Agents & journal »,
  « Synchroniser ». Automatique seulement après la bascule (le Pilote écrira dans la base) ou si le serveur reçoit un accès
  au Drive (non décidé).
- **Accès de Claude Code à la version d'essai** : `new.troistiers.space` ajouté aux hôtes autorisés de l'environnement cloud
  `troistiers-site` (11/12) ; le mot de passe partagé n'est écrit dans aucun fichier : PA le redonne quand il faut vérifier.

## Besoins des lieux et suites (12 au 14/12/2026)

PR #182 à #184 et space2#18, fusionnées.
- **Documents de l'entretien et de la bibliothèque : 20 Mo au plus** (space2#18, #182 ; les liens restent à 8 Mo).
- **Lieux fictifs sur la version d'essai** (#183) : `/lieux-a-soutenir` montre trois exemples
  (`data/lieux-a-soutenir.exemple.json`, pastille « Exemple fictif ») seulement sur l'essai et quand aucun vrai lieu n'est listé.
  Hulplanche n'apparaît pas tant qu'aucune affiliation validée d'un·e adhérent·e ne la relie à la guilde sur CTG
  (`guild_member_places`) : à régler sur CTG, pas sur le site.
- **Besoins : ChangeTheGame est la source (décision de PA du 14/12)**. Un besoin vit toujours dans une quête (la quête est le
  chantier, les besoins sont les bénévoles, la levée de fonds sert la quête « rénovations »). En attendant, **lecture croisée**
  (#184, `src/lib/besoins-croises.ts`, `ListeBesoins.astro`) : besoins des quêtes **publiques** de la guilde du lieu, puis ceux de
  l'entretien Space2 qui ne les répètent pas, chacun avec sa source ; `/lieux/besoins` (partenaires financiers) n'est **pas**
  restreint aux quêtes publiques (choix de PA). Suite : fiche `docs/besoins/besoins-lieux-ctg.md` (fonction CTG
  `propose_lieu_needs` : besoins d'un entretien proposés à la guilde du lieu avec une quête suggérée, validés dans « Mon
  assistant ») ; Space2 envoie les besoins nouvellement cochés (space2, branche `besoins/vers-ctg`, fermé tant que
  `CTG_BESOINS_PROPOSES` n'est pas `true`).
- **« À soutenir » homogène (décisions de PA du 15/12 : 1B, 2A)** : la page `/lieux-a-soutenir` (menu « À soutenir ») a deux parties,
  **Lieux** et **Projets et groupes de travail**. Un besoin a un seul endroit qui fait foi, jamais recopié (sauf le versement unique
  à l'activation d'une quête). Lieux : besoins Space2 en lecture croisée, puis montée vers la guilde du lieu **avec validation**
  (1B, fiche `docs/besoins/besoins-lieux-ctg.md`). Projets : avant la quête, besoins ouverts rendus publics par le ou la référent·e
  sur la fiche (case « public » + « les besoins peuvent circuler publiquement »), selon le gradient (`projets_a_soutenir`, jamais
  un projet sensible ni un champ de la salle d'attente ; titre seulement s'il est public, sinon « Un projet de Trois-Tiers ») ;
  après l'activation : besoins ouverts de la quête lus chez CTG si la quête est publique ; quête suspendue ou archivée : rien
  (`src/lib/projets-a-soutenir.ts`, migration `20261215100000_projets_a_soutenir.sql`, tests `supabase/tests/projets_a_soutenir.sql`).
- **Review de Yan (15/12)** : corrections sans décision (#187 : accueil, recherche dans la liste des lieux, premier appel de
  30 min + autodiagnostic, sphères sous-titrées « l'angle humain / technique / du vivant », retour dans les savoirs, Faire
  réseau sans états internes, bouton « Adhérer » expliqué). **Décisions de PA du 15/12** : **statuts** = « Sans adhérer » (on
  est de la communauté par défaut ; « observateur » n'est plus présenté comme un statut, id `observateur` inchangé, droits
  inchangés), « Adhérer » (seul statut payant), « S'engager » (groupe de travail, accompagnant·e, effectif) ; **tarif
  solidaire** : on écrit à la coordination, solution construite ensemble, aucun code promis ; **expéditions réservées aux
  adhérent·es**, prix propre à chacune (payante ou subside), la réduction de 20 % ne vaut plus que pour les événements ;
  **une seule liste** d'accompagnant·es (« accompagnant·es régulier·es et intervenant·es occasionnel·les », `groupe` gardé
  dans le yaml sans être affiché). Ensuite (accord de PA du 15/12) : **accueil par pertinence** (les directions du profil
  choisi d'abord, puis « Aussi utile » : celles des autres profils, sans doublon) ; rubrique **Actualités** (ex-Événements :
  Nouvelles du réseau, Agenda, Tiers à Tiers, Expéditions ; les nouvelles quittent Apprendre). Suite (décisions de PA
  du 15/12, #192) : offre **« Réalisation complète »** (« faire à la place » : Trois-Tiers compose et coordonne l'équipe qui
  réalise le lieu de A à Z ; sur devis, base 900 € HTVA par jour ; `/services`, `/accompagner/sur-mesure#realisation`) ; durées
  **données en exemple** (diagnostic 2 jours, scan 5 jours, `jours_exemple: true`) ; Instagram gardé ; page **`/expeditions`**
  (Actualités › Expéditions, `expeditions` de `contenu.yaml`, textes de l'artefact « Spaces for Life » de PA, sans lien de visio ni téléphone ; on candidate sans être membre, le lieu sélectionné adhère) :
  voyage d'études Spaces for Life en France (mai 2027, 4 jours, Erasmus+, candidatures jusqu'au 31/12/2026, lieux belges
  d'abord ; candidature par l'enquête Space2 dans l'entretien du site). **Enquêtes ouvertes sans adhésion** (option A de PA du
  15/12) : `communaute.yaml` › `nourrir_lieu` › `enquetes_ouvertes` (id de la campagne Space2 + titre) ; une personne connectée par la
  connexion unique CTG (jamais anonyme) y répond en entier, documents compris, sans la limite de l'essai (`enqueteOuverte`,
  `essaiPourEntretien` de `src/lib/entretien-essai.ts`). Pas retenu : observatoire ludique, compétences
  lisibles par les IA. **Partenaires** (retour de Yan,
  15/12) : d'abord les types de partenariat (`partenariat` et `forme` dans `contenu.yaml`, plus « Adhésion d'équipe » pour les
  organisations lues chez CTG ; textes proposés par Claude, à corriger par PA), puis une seule liste alphabétique avec
  l'étiquette du type. Capitalisation et Savoirs se renvoient l'une à l'autre.
- **Visibilité des quêtes CTG** : `public_visibility = 'private'` (le défaut) veut dire « absente des sites extérieurs », pas
  « cachée » ; dans CTG, toute quête publiée se consulte (migration CTG 20261127160000). Ce n'est donc pas une faille.

## Vocabulaire (décision de PA du 7/12)

On parle de **lieux à haute valeur ajoutée territoriale** (ou « lieux » quand c'est clair), jamais de « tiers-lieux » au sens
générique ou global. Restent : maisons de repos / de retraite (mot du porteur de projet), noms propres (lieux, réseaux,
partenaires : France Tiers-Lieux, Compagnie des Tiers-Lieux…), intitulés officiels (appel « Tiers-lieux ruraux », Fresque des
Tiers-Lieux, études et programmes), biographies des accompagnant·es et archives (savoirs, Tiers à Tiers). La tâche planifiée
« Traduction et rédaction des brouillons » applique la règle aux résumés et enjeux non validés.

## Navigation (audit du 1er décembre 2026)

Audit et maquette : https://claude.ai/artifact/4RKGz9iUfSZ7Cm9XwLfBfY (ancien site Odoo comparé, manques, plan en six
étapes). **Étape 1 faite (branche `nav/rubriques-onglets`)** : cinq rubriques à onglets décrites dans `src/lib/navigation.ts`
(Accompagner : /accompagner, /instruments ; Lieux : /carte, /lieux-a-soutenir, /observatoire, /lieux/presenter ; Apprendre :
/communaute, /agenda, /ressources ; Projets ; Trois-Tiers : /trois-tiers, /association, /contact), barre d'onglets affichée
par `Base.astro`, « Adhérer » et « Espace membre » à côté du menu ; **plus aucun lien vers Streamlit** dans les pages
(entretien natif via /lieux/presenter ; seul `/space2/entretien` reste en lien secondaire pour le dépôt de documents).
**Étape 3 faite (branche `membre/barre-laterale`)** : barre latérale commune à toutes les pages `/membre/*` (`src/lib/navigation-membre.ts`, rendue par `Base.astro` ; rangée qui défile sur téléphone) : Accueil (tableau de bord « Ce qui vous attend » + « Vos espaces »), Mon lieu, Projets, Bibliothèque, Outils, Mon adhésion (codes d'adhésion inclus), Coordination (badge équipe ou administrateur : `/membre/coordination`, compteurs salle d'attente, revue, à classer, à publier, brouillons, Pilotes, état de l'interrupteur). **Étape 4 faite (branche `contenus/ancien-site`)** : onglets Accompagner › Sur mesure, Le 360°, Accompagnant·es (`data/accompagnement.yaml` : sphères, portefeuille, accompagnant·es ; photos reprises de l'ancien site le 4/12, décision de PA : `public/accompagnants/`, `public/equipe/` ; lien « Profil ChangeTheGame » par `ctg_profil`, seulement pour un profil CTG visible sur les sites publics) ; Apprendre › Tiers à Tiers (`data/tiers-a-tiers.yaml` + 7 articles complets `data/tiers-a-tiers/<id>.md`, liens et codes des enregistrements Zoom retirés ; « Et si on parlait cash » réservé sur Odoo et « Outils numériques » sans article : listés sans texte) ; équipe complétée (Eveline Lambertz, Yannick Vilain ; bloc « Elles ont contribué » : Romane Cloquet, Marie Godart ; Isabelle Bierlaire), « Rejoindre l'équipe » sur /association ; `src/lib/accompagnement.ts`. **Étape 6 faite (branche `formulaires/partage`, décisions de PA du 1/12)** : **lettre d'information et inscriptions aux événements restent sur Odoo** (migration vers CTG plus tard) : `/agenda` relit les événements à venir de la page `/event` d'Odoo (balisage schema.org, cache 30 min, `src/lib/odoo.ts`, `ODOO_URL` ou `liens.odoo` de `data/contenu.yaml`), bouton « S'inscrire » vers Odoo, lien « Lettre d'information » (Odoo `/newslettersub`) dans le pied de page ; **attention : quand troistiers.space passera sur ce site, Odoo devra garder une autre adresse**. Quatre formulaires (`src/lib/formulaires.ts`) : contact et premier appel (`/contact`), `/proposer/evenement`, `/proposer/tiers-a-tiers`, `/proposer/ressource` ; messages dans la base (`messages_site`, migration `20261201100000_messages_site.sql`, dépôt par le serveur seulement, piège à robots, 5 envois / 15 min / IP), boîte `/membre/coordination/messages` (à traiter, traités, écartés, note interne, effacement définitif) ; pas d'alerte par e-mail (aucun service d'envoi choisi). **Graphisme, première passe (branche `design/codes-ctg`, demande de PA du 1/12)** : codes visuels de ChangeTheGame (Space Grotesk + DM Sans servies par le site, cartes blanches arrondies à ombre douce, pastilles, onglets segmentés, bandeau d'en-tête au dégradé, en-tête translucide) avec la couleur de Trois-Tiers, le **terracotta** (`--terracotta: #c37450` pour la marque, `--accent: #a95a36` pour textes et boutons, contraste 5:1) ; les trois tiers gardés (terracotta, vert, bleu) ; mode sombre. Tout est dans les variables de `Base.astro`. Reste de l'étape 5 : photos, logo.
**Savoirs (demande de PA du 4/12, branche `contenus/bibliotheque-ouverte`)** : la « Section publique » de la base de connaissances
Odoo (article 108, 135 articles) reprise dans Apprendre › Savoirs (`/savoirs`, recherche, `/savoirs/<id>`) ; import reproductible
`scripts/importer-odoo-savoirs.mjs` (arbre lu par `/knowledge/public/children`, Markdown dans `data/savoirs/`, images en WebP et
documents ≤ 15 Mo copiés dans `public/savoirs/<id>/`, jamais de lien vers Odoo ; liens et codes Zoom retirés) ; les rencontres Tiers à
Tiers déjà publiées ne sont pas dupliquées (`tiers_a_tiers`, redirection) ; `src/lib/savoirs.ts`. Non repris : documents > 15 Mo,
pièces jointes non publiques sur Odoo, images Google Docs et vignettes YouTube (hôtes bloqués ici ; relancer l'import ailleurs).
**Actualités et opportunités du Pilote (option A du 1/12, branche `pilote/communications`)** : **contrat 1.2** (clés facultatives `communications`, `opportunites`, `fiches` ; l'artefact n'envoie que ce qui peut sortir : posts validés/programmés/publiés, ni internes ni sensibles ; seulement les appels et événements externes, sans notation ni rapprochement ; fiches partagées) ; fiche à donner à la session de l'artefact : `docs/pilote/propositions/communications-opportunites.md` ; base : `importer_pilote_com` (migration `20261201120000_pilote_communications.sql`), appelé après l'import principal (synchro automatique et dépôt manuel) ; site : rubrique **Actualités** (Nouvelles du réseau, Appels et opportunités, Capitalisation, page par nouvelle), « Dernières nouvelles » sur l'accueil, appels ouverts sur l'accueil membre ; gradient : public = diffusion publique, adhérent·es (N2) = aussi WhatsApp et « Membres de Trois-Tiers », opportunités N2 (le public n'en voit que le nombre), fiches N0 ; interrupteurs `pilote.fonctions.communications` / `opportunites`. Les événements du Pilote ne sont pas repris (l'agenda lit Odoo). **En service depuis le 11/12** (l'artefact envoie le 1.2 ; filets de sécurité du site, voir « Review d'Eveline et suites »).
**Lisible par les IA (demande de PA du 1/12, branche `ia/llms-markdown`)** : convention llms.txt (`/llms.txt`, `/llms-full.txt`, chaque page publique en `/<page>.md`, `/sitemap.xml`, `/robots.txt`), Markdown produit à partir des pages vues en anonyme (`src/lib/ia.ts`, middleware), liste blanche des pages publiques (jamais `/membre`, `/admin`…) ; **indexation fermée tant que `INDEXATION_OUVERTE` n'est pas `true`** (à ouvrir le jour de la mise en ligne, avec `SITE_URL`) ; mode d'emploi `docs/ia-llms.md`. En attente de PA : exemples de sites, noms des rubriques, droits photos, informations manquantes.

**Version d'essai en ligne (option A du 1/12, branche `essai/en-ligne`)** : Infomaniak, Hébergement Web, site Node.js sur `new.troistiers.space` (2/12 ; Odoo garde troistiers.space ; tierslieux.eu prévu ensuite), `scripts/mettre-a-jour-essai.sh`, commande `node --env-file=.env dist/server/entry.mjs`, mot de passe partagé `ESSAI_MOT_DE_PASSE` sur tout le site sauf `/sante`, bandeau « Version d'essai », données réelles, paiements non testés là ; **pas de synchro automatique du Pilote** (dépôt manuel, voir « Review d'Eveline et suites ») ; mode d'emploi `docs/essai-en-ligne.md`.

**Mise en ligne sur troistiers.space (15/12)** : liste de contrôle https://claude.ai/artifact/R69KFHH3VfGzpva2iQdyey
(décisions de PA, contenus, Odoo / CTG / Stripe, jour J, vérifications). Côté site : anciennes adresses d'Odoo redirigées
(`src/lib/anciennes-adresses.ts`, 102 adresses du plan du site ; `/event` et `/newslettersub` vers `ODOO_URL` s'il a un autre
domaine), page 404 (#196) ; accessibilité (#194) et vitesse (#195 : photos WebP par `scripts/optimiser-visuels.mjs`,
compression gzip `src/lib/compression.ts`). Page **`/mentions-legales`** (« Mentions légales et confidentialité », #197, lien dans le pied de page, `/terms` y renvoie) : projet
rédigé d'après ce que fait le site, **à valider par PA** ; restent « à compléter » : responsable de la publication, régions de
Supabase de CTG, de Render et de Supabase de Space2, durées de conservation, garanties des transferts vers Anthropic et Voyage AI.
Suite du 15/12 (#198 à #202) : aperçus des liens partagés (Open Graph, `scripts/images-partage.mjs`, `public/partage/`) et icône
du téléphone ; **pages anglaises rattrapées** (`i18n/en.yaml`, titres et résumés des articles marqués « restent en français »,
`{n}` à la place des chiffres qui changent ; « lieux à haute valeur ajoutée territoriale » = « places with high territorial added
value », traductions à faire relire) ; formulaires relus (envoi depuis `/en/…` reste en anglais, pages Proposer en anglais
`aVersionAnglaise`, focus sur le premier champ à revoir) ; données structurées schema.org de l'organisation sur l'accueil
(`src/lib/donnees-structurees.ts`). Pas d'alerte par e-mail à l'arrivée d'un message (aucun service d'envoi choisi).

## Branchements à venir

- Space2 → Portfolio et carte : **branché le 19/11** (space2#2 : clé de lecture seule `SITE_READ_SECRET`, n'ouvre que
  `GET /lieux` ; site : `SPACE2_API_URL` + `SPACE2_API_SECRET` dans `.env`). Carte interactive Leaflet sur `/carte`
  (fond OpenStreetMap, filtres par catégorie et « à soutenir », seuls les champs publics utiles partent au navigateur).
  À surveiller : les tuiles OSM conviennent à un trafic modéré ; au-delà, prendre un fournisseur de tuiles.
- ChangeTheGame → Projets et Agenda : nouvelle fonction CTG qui ne renvoie que les quêtes et événements publics de la
  guilde (le flux `site-feed` actuel ne filtre peut-être pas la visibilité).
- Space2 → Observatoire et enquêtes (19/11) : space2#3 ajoute `GET /observatoire` (agrégats seulement, rien sous
  3 lieux par périmètre) et `GET /campagnes` (enquêtes actives), lisibles avec la clé du site. Site : `/observatoire`
  (Belgique, filtre par région) et « Nourrir votre lieu » sur `/membre` (entretien `?entretien=general`, enquêtes
  `?campagne=<code>` ; espace `nourrir_lieu`).
  Gradient prévu par `communaute.yaml` (actif → son territoire, équipe → tout) : pour l'instant tout le monde voit
  les agrégats ; le détail par lieu n'existe pas encore dans l'API.
- Connexion unique avec Space2 (décision du 20/11 : l'entretien reste dans Space2, sans double connexion ni menu) :
  `/space2/entretien[?enquete=code]` demande un ticket à Space2 (`POST /sso/ticket`, space2#5) avec le jeton CTG de la
  personne ; Space2 vérifie ce jeton auprès de CTG, renvoie un ticket à usage unique (2 min), puis ouvre sa propre
  session pour le même e-mail. Lien direct `/entretien?…` : aucun menu. Sans jeton (démo) : lien sans ticket.
  La fenêtre intégrée (iframe Streamlit) a été abandonnée : cookies tiers bloqués, Space2 redemandait l'e-mail.
- **Entretien natif sur troistiers.space** (décision du 20/11, option A ; **fonctionne en local le 20/11**, compte de PA) : `/membre/entretien[?enquete=code]` (choisir
  son lieu, son rôle, « raconter le lieu » ou « exprimer ses besoins », reprendre un entretien) et
  `/membre/entretien/<id>` (conversation). API Space2 `/entretien/*` (space2#6) : même agent de collecte que
  l'app, réponses dans les mêmes tables ; chaque appel porte la clé du site + le jeton CTG (`X-CTG-Token`), vérifié
  par Space2 ; conversation enregistrée (table `entretiens_site`, migration_021), visible de sa seule propriétaire.
  `/space2/entretien` (application Space2 en plein écran) reste en lien secondaire (dépôt de documents).
- Space2 → Bibliothèque (décision du 19/11) : adhérents, actifs et équipe ; **50 questions par personne et par mois**
  (`assistants.adherent.inclus_par_mois`), comptées par le site dans `.donnees/quotas.json` (hors dépôt ; repart
  de zéro si le site change de machine sans ce fichier). Page `/membre/bibliotheque`, une question de suivi possible.
  space2#4 : `/ask` accepte la clé du site avec un **agent distinct, public par défaut** ; `SITE_ASK_FULL_ACCESS=true`
  (Render) l'ouvrirait au mode complet hors confidentiel. **Décision du 19/11 : rester en public** tant que les lieux
  n'ont pas été prévenus que leurs réponses non confidentielles seraient lisibles par les adhérents. Plafond site : 10/min.
  Plus tard : comptage dans CTG avec les packs de tokens.
- **Bibliothèque native, version complète** (décisions du 20/11) : `/membre/bibliotheque` (profondeur Léger / Moyen /
  Profond = Haiku / Sonnet / Opus ; une question profonde compte pour 3, `assistants.adherent.poids`), conversations
  gardées chez Space2 (`conversations_bibliotheque`, les mêmes que dans l'app Space2), `/membre/bibliotheque/<id>`
  (suite, « + Ajouter à la bibliothèque » sous chaque réponse), `/membre/bibliotheque/contribuer` (note, lien, document
  PDF/docx/txt/md ; ses contributions, qu'on peut retirer). API space2 `/bibliotheque/*` (clé du site + jeton CTG).
  **Contributions ouvertes et immédiates** (choix de PA) : doc_type `contribution_site`, cherchable tout de suite par
  l'agent du site (outil `search_member_contributions`, contenu signalé « non vérifié ») et par l'app Space2.
  Liens : sites publics seulement (adresses internes refusées), 8 Mo au plus.
- **Au-delà de 50 questions : packs payants en euros** (décisions du 20/11) : **50 questions 5 €, 200 questions 15 €,
  sans limite de durée**, sur le Stripe de Trois-Tiers piloté par CTG. CTG (branche `trois-tiers/packs-questions`) :
  migration `20261120150000_guild_credit_packs.sql` (packs, achats, journal ; décompte atomique `consume_guild_credits`,
  testé sur Postgres), `guild-credits-checkout`, `guild-credits` (solde, décompte), crédit par `guild-euro-webhook` et
  `guild-euro-confirm` ; packs chargés par `docs/trois-tiers/packs-questions.sql`. Site : `/membre/bibliotheque/packs`
  (+ `/retour`) ; quota du mois d'abord, puis questions achetées, décomptées chez CTG après la réponse ; une question
  profonde (3) n'est jamais coupée entre les deux. Ouvert seulement si le paiement en euros de la guilde l'est.

## Brief technique « permissions, badges et opportunités » (23/11)

Brief : https://claude.ai/artifact/Gb8EGhnLSAdmS7f7Xvz7Db (niveaux N0 à N5, badges de statut / contextuels /
fonction, matrice de diffusion, cycle de vie, 8 lots). Décisions du 23/11 :
- **Base Trois-Tiers = projet Supabase dédié au nom de l'ASBL, région UE (Francfort), sauvegarde chaque nuit sur
  le Mac mini** (option 1A). Elle est maître des projets, missions, contenus, badges de fonction et contextuels.
- **Membranes, partage** : ChangeTheGame dit qui a quel badge de statut (adhésions) ; la base Trois-Tiers dit ce
  que chaque niveau voit (matrice, étapes, sensibilité), remplie au départ d'après `communaute.yaml`.
- **Alliés et partenaires territoriaux voient les budgets** (N3 complet) ; badge Financeur accordé par la
  coordination ; anciens membres d'équipe : lecture 3 mois après clôture.
- Étape 0, failles CTG corrigées (à mettre en production par Lovable) : changethegame#15 (salons, messages,
  réponses, pièces jointes, sous-tâches, `unit-agent`) et #16 (décisions et votes, poids recalculé par la base).
- **Lot 1, socle** (branche `lot1/socle`) : `supabase/migrations/` de ce dépôt, tests `supabase/tests/socle.sql`
  (34 vérifications, `scripts/tester-base.sh`), recopie du badge de statut à chaque lecture du profil CTG
  (`src/lib/base.ts`, `TT_BASE_URL` + `TT_BASE_SERVICE_KEY`), sauvegarde `scripts/sauvegarde-base.sh`.
  Mode d'emploi : `docs/base-trois-tiers.md`. **Base créée et branchée le 23/11** (projet `djbvypinnoblgnuueonr`,
  recopie de la fiche de PA vérifiée).
- **Lot 2, badges contextuels et cycle de vie** (branche `lot2/cycle-de-vie`) : migration `20261123130000_lot2_cycle_de_vie.sql`
  (création, diffusion, étapes avec plafond par étape et verrou, candidatures, revue, clôture : badges expirés,
  lecture 3 mois) ; site `/membre/projets`, `/membre/projets/<id>`, `/membre/revue` ; appels au nom de la personne
  (clé serveur + identifiant CTG, vérifié par la base). Tests : 95 vérifications (`scripts/tester-base.sh`).
- **Lot 3, étape 1 — tâches et import des Pilotes** (branche `lot3/taches-import`) : migration
  `20261123140000_lot3_taches_import.sql` (tâches complètes, sous-tâches, contenus, alias de personnes,
  `importer_pilote`), site (tâches sur la fiche projet, `/membre/taches`), `scripts/extraire-pilote.mjs`.
  Pilote du pivot : 44 tâches, 140 sous-tâches → projet « Pivot stratégique Trois-Tiers » (sensible), couloirs gardés.
  Décision du 23/11 : **A3** — site en ligne sur un serveur (copie de secours sur le Mac mini plus tard), condition
  pour le connecteur MCP (étape 2) ; l'équipe se connecte une fois au site pour être reliée. Tests : 117 vérifications.
- **Pilote natif** (25/11, branche `lot3/pilote-natif`) : `/membre/projets/<id>/pilote`, design et actions de l'artefact
  (Tableau par couloirs, Planning avec congés `data/conges.yaml`, filtres, compteurs), enregistré dans la base
  (migration `20261125100000_lot3_pilote_natif.sql` : couloirs, responsables par code, suppressions, `pilote_projet`).
  Polices Fraunces et Public Sans servies par le site (@fontsource). Tests : 130 vérifications.
- **Pilote 3/3** (25/11, branche `lot3/pilote-33`) : décision **1A** (chaque mission = un projet de la base, le Pilote 3/3 =
  projet racine + tableau de bord) ; « Ma journée » et l'analyse des PV par Claude : plus tard. Pendant la transition,
  l'artefact reste le lieu de travail, le site en garde une **copie synchronisée en lecture seule** (migration
  `20261125120000_lot3_pilote_missions.sql`, `importer_pilote_missions` reçoit l'export JSON tel quel) ; page
  `/membre/pilotes/pilote-33`, **au design de l'artefact** (25/11, demande de PA : Tableau, Missions, Planning, Salle
  d'attente, Agents & journal + Synchroniser, recherche, fiches ; CSS de l'artefact limité à `.p33`). Synchro automatique bloquée :
  l'artefact appartient à une autre organisation claude.ai qui refuse ArtifactData depuis Claude Code ; PA règle
  l'accès : refusé encore le 26/11 malgré son statut d'éditeur, et aucun réglage d'organisation ne l'autorise. **Option 2
  retenue (26/11)** : une tâche planifiée du compte Trois-Tiers (Mac mini, propriétaire de l'artefact) écrit l'export toutes
  les 2 heures dans le Drive (« synchro par le Mac » : la page du Pilote, ouverte sur le Mac mini, exporte elle-même ;
  dossier `Trois-Tiers 3/3 / Synchro site`) ; le site relit le dossier toutes les 2 heures, fichier `pilote….json` le plus récent (`PILOTE_33_EXPORT`,
  `src/lib/synchro-pilote.ts`, mode d'emploi `docs/synchro-pilote.md`) ; le dépôt manuel reste possible. **Décision du 27/11 : option D, « l'artefact laboratoire, la base source de vérité »** (rapport :
  https://claude.ai/artifact/QAo2jA2scqsTW8dGgUz98i). L'artefact Pilote innove sur la forme et sur ce qu'on extrait des
  comptes rendus ; la base Trois-Tiers est l'endroit où ces données vivent, s'affichent et se mettent à jour. L'artefact
  ne garde aucune donnée propre : il écrit dans la base et la relit. Changement de **forme** de l'artefact : libre.
  Changement de **structure** : bac à sable, puis paquet versionné, puis le site ; chez les autres communautés, désactivé.
  **Gel immédiat** : plus aucune nouvelle fonction du Pilote côté site (tableau, missions, planning, tâches) avant la
  bascule, sauf ce qui sert à la diffusion (gradient, résumés publics, enjeux, personnes affichées) ; une fonction
  demandée par PA est proposée comme **paquet** (étape 3). Étapes, une branche et une PR chacune : 1 contrat de données v1
  (`docs/pilote/contrat-donnees.md`, `schemas/pilote-v1.json`, migration `20261127100000_pilote_contrat_v1.sql`, #45 :
  export sans `schema_version` encore accepté pendant la transition, v2 refusée, `supprime: true`, champs inconnus
  journalisés ; jeu de test anonymisé par `scripts/anonymiser-pilote.mjs`) ; **l'artefact envoie la v1.0 depuis le 27/11** (fichier
  `pilote-33-export.json`, lun.-ven. 9 h 52, 11 h 52, 13 h 52, 15 h 52 ; champs `contrat`, `maj_par`, `notes_liste`, suppressions sans
  titre : alignés par la migration `20261127150000_pilote_contrat_v1_alignement.sql` ; diffusion du contenu du Pilote : **option A
  du 27/11**, on garde le gradient du 25/11, pas « tout réservé à l'équipe par défaut ») ; 2 bac à sable (base `tt-bac-a-sable`,
  `scripts/bac-a-sable.sh`, `.env.bac-a-sable` seul lu, `npm run dev:bac-a-sable` sur le port 4322, bannière, production
  refusée, synchro du Pilote réel et publication CTG coupées ; mode d'emploi `docs/pilote/bac-a-sable.md`) ; 3 paquets (gabarit et parcours `docs/pilote/proposition.md`),
  journal `docs/pilote/NOUVEAUTES.md` (socle / paquet, version du contrat), interrupteurs `pilote.fonctions.<id>` et
  `pilote.contrat` dans `communaute.yaml` (`fonctionPilote()`, désactivé par défaut ; un test vérifie la cohérence) ; 4 journal des retours provisoire (`/membre/pilotes/pilote-33/retours` ; la copie reste en
  lecture seule, les gestes de l'équipe sur la fiche d'une mission deviennent des retours en file, table `pilote_retours`,
  vérifiés à l'import ; migration `20261127170000_pilote_retours.sql`) ; **contrat 1.1** (27/11, fiche de proposition de
  l'artefact acceptée) : sous-tâches repérées par leur identifiant stable (`st-…`) et leur date, suppressions de missions et
  d'absences signalées, traces `pilote_suppressions` affichées à l'équipe (« retiré dans l'artefact ») ; migration
  `20261127190000_pilote_contrat_v1_1.sql`, `communaute.yaml` `pilote.contrat: "1.1"` ;
  5 bascule après mise en ligne (connecteur MCP `pilote_lire` / `pilote_agir`, la base l'emporte) — **confirmé par PA le 1/12 (option A) : on attend la mise en ligne avant de transvaser ; d'ici là, artefact + retours, copie en lecture seule sur le site** ; 6 Pilote commun
  (après le 7/12 ; copies CTG et Poiethic du Pilote figées dès maintenant). Points avec PA : fin de l'étape 1, bac à sable
  en marche, avant la bascule.
  **Familles** (25/11) : fonction socle (stratégie,
  admin, finances, instruments, **volet animation**), coordination (marché public wallon), groupes de travail (SDC, AMO et
  réseau d'accompagnants, réseaux européens, tiers-lieux en maison de retraite, **réseau territoires**, **institut
  recherche et données**, **pistes à dispatcher** par la coordination) ; classement propre au site, corrigeable dans le
  Pilote (migration `20261125203000_lot3_pilote_familles.sql`). « Mission ASPA » (FRB) = la mission à Spa menée
  par Aurélie Portois (bruit de transcription), groupe AMO ; à renommer dans l'artefact. **Gradient** (25/11, étude sur 10 missions, artefact https://claude.ai/artifact/ATKxBTUwMEu9jjb3UMhrjv) :
  1A budget aux N3 dès la négociation ; 2A versions sous N4 proposées par un agent, relues par le référent (à faire,
  étape 2) ; 3A équipe salariée membre d'équipe du Pilote 3/3 et référente de ses missions, automatiquement à la liaison ;
  4 défaut par famille (socle sensible, coordination semi-sensible + validation du lieu, GT semi-sensible) ; migration
  `20261125204700_lot3_gradient_decisions.sql`, réglages de l'échantillon dans un fichier privé. **Page publique Projets**
  (25/11) : missions et groupes de travail lus dans la base par famille, selon le gradient (public = N0 ; connecté = aussi
  les projets réservés aux membres, avec lien vers la fiche) ; **résumé public** rédigé par Claude, validé d'un clic sur
  la fiche (migration `20261125210000_resume_public.sql`) ; **enjeux** (2-3 phrases, gradient des besoins, migration
  `20261125213500_enjeux.sql`) ; `/membre/projets` en vignettes ou liste, filtres famille et groupe. Enjeux visibles
  dès N2 (adhérents), **personne qui pilote** affichée aux membres connectés avec un lien vers son profil ChangeTheGame (aucun e-mail ; jamais au public), page
  `/membre/projets/brouillons` (tout valider d'un coup) ; migration `20261125214500_lead_enjeux_membres.sql` ; le 26/11 : **personnes impliquées** sur les vignettes et la fiche (rôles sur le projet + porteurs de
  tâches, selon la matrice : N3 pendant le projet ; migration `20261126183000_personnes_projet.sql`) ; brouillons lus et validés en une
  seule requête (base en ligne lente : `TimeoutError`, migration `20261126182200_brouillons.sql`). Tests : 200 vérifications.

## Projets Trois-Tiers ↔ quêtes ChangeTheGame (palier 1, sans synchronisation automatique)

Fiche de référence (correspondance des champs, gradient, règles anti-doublon, feuille de route) :
https://claude.ai/artifact/QeYwiZKRp7Btcaacvabwr6. Décisions de PA du 26/11/2026 :

1. **Qui décide qu'un projet devient quête** : le référent propose, la coordination valide (plus tard : automatique
   pour les projets transparents).
2. **Une quête créée directement dans la guilde sur CTG n'est jamais recréée** : elle entre dans la base comme projet
   de provenance `ctg`, dans une file « à classer » par la coordination. Rien n'est adopté sans décision.
3. **Commentaires** : un seul fil, sur la quête CTG, synchronisé et affiché aussi sur la fiche du site (palier 2, pas
   maintenant). Ce qui est sensible reste dans les notes internes de la base.
4. **Un groupe de travail = une quête au long cours.**
5. **Les personnes apparaissent sur la quête par défaut**, informées au préalable et libres de se retirer (palier 3).
6. **Licences** : code AGPL-3.0, contenus CC BY-SA 4.0 (PR #32 de ce dépôt, changethegame#20, space2#11).

Règles :
- La base Trois-Tiers reste maître du projet. CTG ne reçoit que la face publique (N0) ou réservée à la guilde ; un
  projet sensible n'est jamais publié.
- Seul le résumé validé part, jamais la fiche, les obstacles ou le budget.
- Lien explicite : `projets.ctg_quete_id` ; aucune publication sans vérifier ce lien.
- changethegame : branche + PR, jamais `main` ; dire à PA ce qu'une fusion change en production.

Étapes du palier 1 (une branche et une PR chacune) : A1 base (tâches ouvertes à contribution, provenance,
correspondances nature / territoire / étiquettes ; migration `20261126190000_quetes_a1_base.sql` ; **CTG n'a que les natures
IDEA, PROJECT, MISSION** : projet et groupe → PROJECT, capitalisé → statut COMPLETED) ; A2 liaison à la main `/membre/quetes/liaison` (quêtes lues en mode admin avec le jeton CTG de la coordination ; relier,
accueillir comme projet `ctg` sans famille, écarter ; migration `20261126230000_quetes_a2_liaison.sql`) ; A3 publication
manuelle (bloc « ChangeTheGame » sur la fiche, proposition du référent dans `/membre/revue`, face publique à copier,
adresse de la quête créée ; liste `/membre/quetes/a-publier` ; migration `20261126194500_quetes_a3_publication.sql`,
**fonctionne de bout en bout en local le 26/11** sur l'offre SDC; choix de la **nature** d'un projet par la coordination, migration `20261126203000_choix_nature.sql`) ; B2 (palier 2) : rapprochement avant création sur `/membre/quetes/a-publier` (quêtes proches, « Relier à cette quête »). A4 lien retour (`website_url` de la quête → fiche du
site) ; A5 lecture des quêtes (fonction CTG `guild-quests`, changethegame#21 : sans jeton, quêtes « Public » seulement ; avec le
jeton d'un·e admin, toutes ; site : section « Quêtes ouvertes sur ChangeTheGame » de `/projets`, sans les quêtes déjà reliées,
migration `20261126220000_quetes_liees.sql`). A4 : fiche publique `/projets/<id>` (#39). Point avec PA quand
A3 fonctionne de bout en bout sur un projet de test. **Palier 2 commencé le 26/11** (go de PA). Décisions : écriture **mixte** (création au nom de la personne de la
coordination, mises à jour par une clé réservée au serveur du site), **codé mais fermé en production jusqu'à la
convention** Trois-Tiers × ChangeTheGame. B1 : fonction CTG `guild-quest-sync` (changethegame#22, table
`quest_external_links`, secrets `SITE_SYNC_KEY`, `SITE_SYNC_GUILD_ID`, `SITE_SYNC_ORIGINS`) ; site : bouton « Publier
automatiquement » sur `/membre/quetes/a-publier`, relecture des faces toutes les 15 min (`src/lib/publication-ctg.ts`,
`CTG_PUBLICATION_AUTO`, `CTG_SITE_SYNC_KEY`), retrait (brouillon privé) si la face n'est plus publique ; seuls les projets
transparents ; migration `20261126234000_quetes_b1_publication_auto.sql`. **Palier 2 terminé le 28/11** (détail :
`docs/quetes/visibilite.md` §7 à 10) : B3 étapes → nouvelles de quête (brouillon à chaque étape, validé par le référent ;
changethegame#23, #55) ; B4 besoins dans les deux sens (`besoins_projet`, la dernière modification l'emporte ; décisions
de PA : propositions d'aide = **compteur seul** dans la base, liste lue en direct par le référent ; changethegame#24, #56) ;
**acceptation unique des propositions** `decide_quest_proposal` (écran CTG et site : crédits $CTG versés + XP + notification
d'un bloc, euros réglés à part ; corrige l'écran CTG qui ne versait rien) ; **fil de commentaires unique** (bloc
« Discussion », fil de la quête lu en direct, écrit au nom de la personne, `CTG_DISCUSSION`, ouvert par défaut ;
changethegame#25 protège aussi les commentaires des quêtes réservées ; #58) ; B5 quêtes nées sur CTG relevées toutes les
15 min dans la file `quetes_a_classer` (aucun projet créé automatiquement ; la coordination relie, accueille ou écarte).
Onglet Projets de `/membre` : vignettes directes, « Rejoindre l'équipe » et « Proposer un projet » visibles (#57).
**Option C (28/11)** : un projet transparent au résumé validé devient une quête publique sans validation (action CTG
`create_auto`, anti-doublon : quête proche → attente sur `/membre/quetes/a-publier`). **Salle d'attente (28/11)** : les
semi-sensibles existantes sont **validées par la coordination (PA)**, retour en arrière possible ; une nouvelle
semi-sensible attend sur `/membre/quetes/salle-attente` ET sur CTG (quête brouillon notifiée aux admins, onglet Travail,
changethegame#28) ; valider d'un côté ou de l'autre (`docs/quetes/visibilite.md` §12). **Présentation (28/11)** : mission
liée à un lieu = « Accompagnement · <lieu> · <enjeu en 2 mots> » (lieu toujours nommé), taille 1 à 3 en étiquette
(accompagnement 1, groupe de travail / expédition 3, autre 2) ; le site tient ces champs, le Pilote les proposera en 1.2
(§13). « Mission ASPA » = À Spa, **client sensible : à régler « sensible »** (jamais de quête).
Sauf la discussion, tout reste derrière l'interrupteur `CTG_PUBLICATION_AUTO` (clé du site des deux côtés). Ensuite : palier 3.
**Visibilité des quêtes (décisions de PA du 27/11)**, contrat commun `docs/quetes/visibilite.md` : les missions et groupes de
travail deviennent des quêtes de la guilde avec la visibilité de leur sensibilité (transparent → publique ; semi-sensible →
membres cotisants : titre, résumé, enjeux ; hors guilde et « galaxie » : rien) ; **les missions sensibles ne deviennent
jamais des quêtes** ; CTG construit un système de visibilité des quêtes appliqué par sa base de données (autre session) ;
**les accès individuels se donnent sur CTG**, le site les recopie comme badges sur le projet ; le site ne publie une quête
réservée qu'après que CTG a confirmé `visibilite_appliquee_par_la_base`. **Codé côté CTG (main) et côté site le 28/11** : visibilité déduite
de `niveau_fiche` (migration `20261128100000_quetes_visibilite.sql`), `status` avant toute quête réservée, `acces_quetes`
recopié en badges (`lecteur_quete` N3, `membre_equipe`, `referent_mission`), bouton « Rejoindre sur ChangeTheGame »
(`quete_du_projet`), quêtes « teaser » sur `/projets` ; interrupteur toujours fermé.
Prévu au départ après le vote du 7 décembre :
publication automatique, commentaires synchronisés, besoins dans les deux sens, tâches partagées, personnes sur la quête.

## Perméabilité Pilote ↔ base ↔ ChangeTheGame (décision de PA du 4/12)

Prolonge le palier 1 projets ↔ quêtes (fiche https://claude.ai/artifact/QeYwiZKRp7Btcaacvabwr6, « Mise à jour du 4/12 »).
La base reste maîtresse des projets, de leur registre et des tâches ; en cas de conflit, la base l'emporte.
- **Quatre classes de quêtes**, déclarées dans `communaute.yaml` › `quetes` (jamais en dur) : missions en cours
  (semi-sensible), projet structurant (semi-sensible), groupe de travail (quête longue, souvent transparente), opérationnel
  du socle (réservé à l'équipe). Correspondance avec les familles du Pilote, les chantiers et les natures ; les pistes ne
  deviennent des quêtes qu'une fois retenues (`aucune`). La coordination peut régler la classe d'un projet à la main.
- Les quêtes semi-sensibles vont sur CTG, filtrées par niveau (suivi = N2 : face autorisée seulement).
- **Toutes les tâches vont sur CTG** : `interne` = équipe (N4) seulement ; `ouverte` = membres qui ont accès à la quête,
  qui peuvent la prendre. CTG renvoie tâches prises ou cochées et heures déclarées (`provenance: ctg`).
- Discussions, réunions, décisions et votes vivent sur CTG ; le site en montre un résumé hebdomadaire par quête (agent,
  filtré par niveau).
- Étapes (une branche et une PR chacune) : **1 base** (branche `permeabilite/1-base`, migration
  `20261204100000_permeabilite_a1_base.sql` : `classes_quete`, `projets.classe` + `classe_projet()`, `taches.visibilite`
  tenue d'accord avec `ouverte_contribution`, registre `projet_registre` + `registre_projet()` qui y ajoute les badges du
  projet et la lecture des anciens, `projet_entites` (lieu concerné, partenaire, financeur, commanditaire ; GUILD, COMPANY ou
  sans fiche), `heures_taches` ; tests `supabase/tests/permeabilite.sql`, cohérence yaml ↔ base `tests/classes-quete.test.ts`) ;
  2 envoi vers CTG (réutilise `ctg_quete_id` et l'anti-doublon ; tâches, registre ; jamais au-delà du plafond de l'étape ;
  **prérequis : changethegame #15 et #16 en production, sinon seulement les quêtes transparentes**) ; 3 retours depuis CTG
  (vers la base puis le journal des retours du Pilote) ; 4 site (filtre par classe, résumé hebdomadaire et lien vers la
  quête, « je prends » vers CTG, fil « Mes quêtes » sur `/membre`).
- Pilote du site toujours gelé (option D) : ces ajouts servent la diffusion. Point avec PA à la fin de l'étape 1 et avant
  le premier envoi réel vers CTG.
- **Socle et sensibilité (relu dans la fiche le 4/12)** : pas de contradiction ; la fiche du 26/11 prévoit déjà qu'un projet
  sensible n'a pas de quête publique, « tout au plus une quête réservée à son équipe, ou rien ». Le socle = quête réservée à
  l'équipe ; la règle « sensible, jamais de quête publique » tient (PA : **1A**). **Finances : option C du 4/12** — le chantier
  FIN du Pilote se partage : `FIN` = finances internes (famille socle-finances, classe socle) ; nouveau chantier `FONDS` =
  recherche de financements (famille socle-instruments, classe structurant) ; fiche pour l'artefact
  `docs/pilote/propositions/chantier-fonds.md` ; tant que le tri n'est pas fait, tout FIN reste au socle. **#15 et #16 en production : vérifié le 4/12** (fonctions
  `room_allows`, `decision_poll_allows`, `guild_audience_allows` présentes sur la base de CTG).
- **Étape 2, envoi (branches `permeabilite/2-envoi` #106 et `permeabilite/2-contrat-ctg`, 4/12)** : CTG : `guild-quest-sync`
  sur `main` (commit 109cec87, autre session ; changethegame#86 fermée en doublon) : `tasks_push` (`taches` : `id`, statut
  TODO/IN_PROGRESS/DONE, `assignes`, `supprime`), `register_push` (`personnes` : `profil_id`, `niveau` ou `null` pour retirer ;
  `classe`), et `changes` (ce qui a bougé sur CTG depuis une date, pour l'étape 3) ; s'appuie sur changethegame#84 et sa
  migration 20261226090000 ; base : migration `20261205100000_permeabilite_a2_envoi.sql` (`classes_quete.code_ctg`, lu dans
  `communaute.yaml` › `quetes.classes.*.ctg` ; `contenu_ctg()` : rien sans quête reliée automatiquement ni si la face ne peut
  pas être une quête, jamais les notes ni ce qui vient de CTG ; mémoire `ctg_registre_envoye` et `ctg_taches_envoyees` pour les retraits ; correctif :
  un appel sans personne ne passe plus `regler_registre` ni `declarer_heures`) ; site : `envoyerContenus()` dans la synchro des
  15 min, derrière `CTG_PUBLICATION_AUTO`. **Prérequis en production : migration de changethegame#84 pas encore appliquée
  (vérifié le 4/12).** **L'étape 3 doit précéder l'ouverture** : CTG prend les tâches et assignations envoyées par la base
  telles quelles ; sans relire d'abord `changes`, une tâche cochée ou prise sur CTG serait défaite au tour suivant. Pas encore fait : quêtes du socle réservées à l'équipe pour les projets sensibles (étape 2b), et
  information préalable des personnes avant leur apparition sur une quête (palier 3). **Décision de PA du 4/12 : option B**,
  on ouvre sans attendre le palier 3 ; la coordination prévient à la main les personnes du registre avant leur apparition
  sur les quêtes (message type : `docs/quetes/prevenir-registre.md`).
- **Étape 3, retours (branche `permeabilite/3-retours`, 4/12)** : à chaque tour de 15 min, **avant** l'envoi, le site lit
  `changes` (guild-quest-sync) depuis un curseur (`curseurs_ctg`, 7 jours la première fois, 91 au plus ; n'avance que si tout
  est passé) et appelle `integrer_retours_ctg` par quête ; si la lecture échoue, rien n'est envoyé ce tour-ci. Base (migration
  `20261206100000_permeabilite_a3_retours.sql`) : dernier état vu sur CTG par tâche (`taches_ctg` : statut, personnes qui
  l'ont prise) ; tâche tenue par le site → reprise directe ; copie du Pilote (lecture seule) → retours en file dans le journal
  du Pilote (`pilote_retours.provenance = 'ctg'` : statut, « Prise sur ChangeTheGame par … ») ; l'envoi renvoie l'état de CTG
  tant que la base n'a pas changé le statut elle-même (la base l'emporte), et garde les personnes qui ont pris la tâche ;
  « bloqué » n'est jamais défait (CTG ne le connaît pas) ; heures → `heures_taches` (provenance `ctg`, une seule fois, seulement
  sur une tâche de la base) ; décisions, nouvelles, messages, réponses et gestes sur les tâches → `evenements_ctg` avec leur
  niveau de lecture (gardés 92 jours, pour le résumé de l'étape 4). Les tâches nées sur CTG ne sont pas adoptées (comptées).
- **Étape 4, site (branche `permeabilite/4-site`, 4/12)** : migration `20261207100000_permeabilite_a4_site.sql` :
  `rang_quete` (rang au registre, niveau sur le projet s'il est N4+, coordination), `projets_visibles` renvoie la `classe`,
  `resume_quete` (7 derniers jours, seulement ce que le rang permet de lire ; heures dès contributeur ; rien hors registre),
  `mes_quetes`. Site : filtre par classe sur `/membre/projets` ; bloc « Cette semaine sur la quête » sur la fiche
  (`ResumeQuete.astro`, lien vers la quête, « Prendre une tâche sur ChangeTheGame ») ; « Je prends sur ChangeTheGame → » sur
  les tâches ouvertes (liste de l'équipe) ; « Mes quêtes » sur l'accueil de `/membre`. **Résumé factuel, sans agent** : le
  site n'appelle aucun modèle. **Décision de PA du 4/12 : option A**, on garde le résumé factuel (pas de clé d'API, aucun
  contenu des quêtes envoyé à un fournisseur d'IA).

## Process des chantiers (8/12)

Handbook de PA et Yann du 8/12/2026, « Process des chantiers : Pilote → troistiers.space → ChangeTheGame », et document
« Pont Pilote, site et ChangeTheGame » (https://claude.ai/artifact/3tNwKsX5afpzy33SGZJ4cC, à relire en entier). Ils
**remplacent** le message du 4/12 sur la synchronisation des tâches vers ChangeTheGame : la perméabilité étapes 2 et 3
(envoi des tâches et du registre, `tasks_push`, `register_push`, retours `changes`) et la création automatique des quêtes
(option C du 28/11, `create_auto`, synchro des faces) sont **abandonnées** ; leur code et l'interrupteur `CTG_PUBLICATION_AUTO` ont été
**retirés le 10/12** (option 5A de l'audit de l'espace membres). Restent valables : l'adhésion simplifiée (3/12), la base 3TS pour
ce qui appartient à 3TS, le gel du Pilote du site (option D), le mode test Stripe, aucun secret, aucune donnée de vrai membre.

Principes :
- **Le Pilote capte, les humains décident.** Aucune quête CTG ni publication publique créée automatiquement ; aucune
  conversion en masse des projets en quêtes ; le Pilote n'écrit jamais dans CTG sans validation humaine.
- **3TS** (troistiers.space) = registre complet de la communauté apprenante ; **CTG** = espace d'interaction (réunions,
  canaux, besoins, fonds, partenaires).
- **Une information, une seule base.** 3TS ne stocke **que `ctg_quest_id`** d'une quête ; tout champ CTG est lu à
  l'affichage par le MCP de CTG, et écrit dans CTG par le MCP (au nom de la personne, après validation).
- Le **référent** est responsable éditorial de son chantier ; poste vacant = la coordination.

Vocabulaire : **signal** (ce que capte le Pilote : compte rendu, transcription, mail, document, canal, apport « Nourrir le
Pilote ») ; **chantier** (GT, mission interne, mission liée aux accompagnants, piste, opportunité) ; **salle d'attente**
(signaux non qualifiés, coordination seule) ; **parties prenantes** (accès à toute la matière du chantier) ; **quête**.

**Vocabulaire du parcours (décision de PA du 8/12, soir) : Champs → Projets → Quêtes.** Un **champ** est ce que le Pilote
détecte (signaux, chantiers à qualifier), visible de la coordination seule ; qualifié par la coordination, il devient un
**projet**, la vitrine de Trois-Tiers (niveau d'affichage choisi) ; un projet qui a son **cadre** et ses **référents** peut
devenir une **quête** ChangeTheGame, et ses référents voient **d'avance, sans le demander, les extraits synthétisés** qui
nourriront la quête. Menus et tableau de bord de l'espace coordination rangés selon ces trois étapes
(`ETAPES_COORDINATION` dans `src/lib/navigation-membre.ts`, seul endroit des libellés). Dans la base, les trois étapes
restent des `chantiers` (statut `a_qualifier` = champ, `qualifie` = projet, `ctg_quest_id` = quête).
**Accès à l'espace coordination (décision de PA du 8/12)** : on garde l'authentification par ChangeTheGame (cotisation et
badges). Admin de la guilde Trois-Tiers sur CTG (profil `equipe`) = badge `coordination` (N5) de la base, posé et retiré à
chaque lecture du profil (déclencheur `personnes_coordination_ctg`, migration `20261209160000_coordination_ctg.sql`) ; aucun
badge à poser à la main (un badge manuel reste possible et n'est jamais touché).
**Salle d'attente des Champs (8/12, branche `champs/salle-attente`)** : `/membre/coordination/champs` (coordination seule) ;
chaque mission de la copie du Pilote sans projet y entre comme champ à chaque visite (`capter_missions_pilote`, signal
provenance `pilote`, type proposé d'après la famille, niveau « parties prenantes » ou « sensible » si la mission l'est) ;
« En faire un projet » (`qualifier_champ` : chantier qualifié, lié à la mission par `projet_id`), « Rattacher », « Écarter »
(réversible) ; compteur `nb_champs` ; migration `20261209150000_champs_salle.sql`, tests `supabase/tests/champs.sql`. **Suite (8/12, branche
`champs/quetes-et-manuel`, demande de PA)** : les quêtes créées dans la guilde sur CTG remontent aussi dans la salle (lues
avec le jeton CTG de l'admin à l'ouverture, `capter_quetes_ctg` ; la base ne garde que l'identifiant) et la coordination
les valide (remplace « d'office un chantier » du handbook) : projet relié à la quête, rattachement (le projet prend la quête
s'il n'en a pas : un projet, une quête), ou écart ; « Créer un projet à la main » (`creer_projet_manuel`), qui pourra devenir
une quête à l'activation si le référent le souhaite. Migration `20261209170000_champs_quetes_manuel.sql`. **Une seule liste
de projets (décision de PA du 8/12, option A)** : les « chantiers » deviennent les seuls projets ; types du handbook (groupe
de travail, mission interne, mission avec accompagnant·es, piste, opportunité ; « idée » = piste) ; « Proposer un projet »
(`/membre/projets`, membres qui cotisent) entre dans la salle comme champ signé (`proposer_champ`, suivi `mes_propositions`,
l'auteur devient partie prenante si la proposition devient projet) ; dans la salle, « Le projet existe déjà… → Fusionner »
(ex-« Rattacher » : la quête ou la mission du Pilote suit le projet s'il n'en a pas) ; **affichage public des nouveaux projets
seulement après le tri de la salle par PA** (interrupteur à venir). Migration `20261209190000_propositions_membres.sql`.
**Identités, territoires (option A de PA du 8/12, branche `identites/territoires`)** : un nom cité peut être un **territoire**
relié à sa fiche `territories` de CTG (communes, provinces, régions ; lue avec la clé publique, rien n'est écrit chez CTG) ;
le Pilote range souvent la commune dans le champ « lieu » : la page Identités propose le vrai lieu lu en tête du titre de la
mission (« La Briktrie · … (Ottignies) »), que la coordination ajoute comme nom à relier (`lieux_cites`, `citer_lieu`) ;
`reperes_projet()` donne le territoire et le lieu reliés d'une mission (pour les filtres et badges par territoire, plus tard).
Migration `20261209200000_identites_territoires.sql`, tests `supabase/tests/identites_territoires.sql`.
**Lieux reliés sur la fiche (option 2 de PA du 8/12, branche `identites/sur-la-fiche`)** : la page Identités ne garde que
les personnes ; lieux, territoires et organisations se relient **au moment où ça sert**, sur la fiche du projet
(bloc « Lieu, territoire et organisations », coordination, `ReperesProjet.astro`, `noms_du_projet`) et depuis la salle
d'attente (« En faire un projet » → lien vers la fiche). Recherche à chips (`ChercheurFiche.astro`) : Lieu, Territoire,
Organisation ou réseau. **Triangle** : la fiche d'un lieu vient de Space2 et garde l'identifiant de sa guilde CTG
(`ctg_entity_id`) ; relier un nom du Pilote à ce lieu donne la guilde sans second lien. **Aucun utilisateur n'atterrit sur
Space2** (décision de PA du 8/12) : un lieu s'ouvre sur sa fiche du site `/lieux/<id>`. Migration
`20261209210000_reperes_fiche.sql`. **Identités en deux onglets (demande de PA du 8/12, branche `identites/onglets`)** : « Personnes » et « Lieux, territoires et
organisations » (`?onglet=entites` : tous les noms cités par les projets, à relier avec la même recherche à chips, liens vers
les fiches qui les citent, lieu lu dans le titre, liste des noms reliés) ; même décision que sur la fiche du projet.
**Liste unique des projets, équipe et types (décisions de PA du 8/12, branche `projets/equipe-types`)** : le **type du handbook
est la seule nature** (option A), plus un type **`socle` « Coordination / socle »** (coordination et socle = la même chose, pas de
marché public ici) ; familles du Pilote `socle-*` → `socle`, `coordination-*` → mission avec accompagnant·es ; la nature de
`projets` suit le type (`nature_depuis_type`). Un projet qualifié reçoit d'office sa fiche (`projets.cree_depuis_chantier`,
remplacée par la mission si on fusionne ensuite une mission du Pilote) ; les anciens projets reçoivent un chantier (type proposé,
à confirmer). **Équipe** (`equipe_projet`, `designer_equipe_projet`) : la coordination désigne le référent (ou « vacant,
coordination »), le référent gère les parties prenantes, la coordination (N5) n'est jamais retirable ; chaque membre de l'équipe
reçoit un badge de projet (`referent_mission` ou `membre_equipe`, N4, retiré avec lui) et voit le projet dans son espace membre.
Page Projets (`projets_membre`) : filtres « Mes projets » et Type, bascule **« Vue coordination »** (coordination seule, fermée par
défaut : la coordination voit alors comme un·e membre, plus ses projets). Fiche : blocs « Équipe du projet » et « Type du projet ».
Migration `20261209220000_projets_liste_unique.sql`, tests `supabase/tests/projets_equipe.sql`.
**Cadre et « Rejoindre » sur la fiche (8/12, branche `projets/cadre-rejoindre`)** : bloc « Cadre pour rejoindre » de la fiche
(`cadre_projet`, migrations `20261209230000_cadre_projet.sql` et `20261209240000_cadre_modalites.sql` ; existaient déjà :
`publier_cadre`, `rejoindre_chantier`, `decider_demande`, `accepter_cadre`, `modifier_intention`, `regler_adhesion_chantier`).
**Option B de PA** : le cadre sert à entrer ; le **contrat de quête de CTG** (`quest_contracts`, OCU) vient ensuite pour les quêtes
qui partagent de l'argent, et reprend le cadre comme point de départ ; enveloppe « prévue » → pousse le référent vers la quête.
Rubriques (`src/lib/cadre.ts`, contrôlées par `verifier_modalites`) : intention, engagements (réunions + note), enveloppe
(absente / prévue), attentes, confidentialité (ouverte / interne / intime + note), type de groupe (transparent / semi-transparent /
fermé ; **règle la visibilité** à chaque publication du cadre, décision de PA du 8/12 : transparent → fiche `transparent` et chantier `public`, semi-transparent → `semi_sensible` / `membres`, fermé → `sensible` / `parties_prenantes`, `appliquer_type_groupe`, migration `20261209250000_type_groupe_demandes.sql`), qui peut entrer, durée, sortie, personnes pressenties ; **un modèle par type
de projet** pour aider le référent. **Réglages de PA du 8/12** : mode d'entrée `ouvert` / `sous_validation` / `ferme` (invitations
seulement) ; droits édition par défaut, lecture réglable par le référent (`regler_droit_membre`, badge `lecteur_projet` N4 droit
`lire`) ; nouvelle version → lecture seule jusqu'à acceptation (édition rendue à l'acceptation ou par le référent) ; **intention
300 caractères**, contrôlée par la base. Fiche pour la session CTG : `docs/chantiers/cadre-ctg.md`. Espace coordination : **Demandes pour rejoindre** (`/membre/coordination/demandes`, `tableau_rejoindre`, compteur `nb_demandes_rejoindre`) : demandes en attente sur tous les projets, et parties prenantes qui n'ont pas accepté le dernier cadre (vue d'ensemble, gardée par PA ; le référent traite les demandes sur la fiche, et les voit sur l'accueil de `/membre` : `mes_demandes_a_traiter`). Page Projets, vue coordination : filtre **« Sans référent·e »** (`projets_membre` › `sans_referent`) ; la désignation se fait sur la fiche, bloc « Équipe du projet ».
**Activation d'une quête (décisions de PA du 8/12, soir ; détail dans `docs/chantiers/cadre-ctg.md`)** : **le cadre est
l'antichambre du contrat** (versé comme contrat en brouillon de la quête ; signatures des parties prenantes ; avenants ensuite) ;
**deux pans** par quête : travail et interactions (membres de la quête : tâches, contrat, réunions, décisions, discussions) et pan
ouvert (selon l'ouverture de la guilde ou le type de groupe : nouvelles, besoins, proposer une contribution) ; création par
`guild-quest-sync` `create`, **activée à la main par le référent ou la coordination** (CTG doit accepter le référent sur la
garantie du site) ; **pont intermédiaire** : un écran pré-rempli de toute la catégorisation CTG à relire avant de créer ;
niveaux : référent → pilote, édition → équipe, lecture seule → pan travail sans écriture (à créer dans CTG). Côté CTG à faire :
signataires du contrat (bug), deux pans, lecture seule, création par le référent, territoires / liens / thèmes à la création,
intention (tagline), mode d'entrée.
**Besoins (décision de PA du 8/12, A + B + C)** : A, les besoins exprimés par un lieu relié au projet (entretien Space2,
`besoins_mis_en_avant`, déjà publics dans l'annuaire) s'affichent sur la fiche membre et la fiche publique du projet, lus à
l'affichage, jamais copiés (`src/lib/besoins-lieux.ts`, `BesoinsLieux.astro`, lieu relié lu par `reperes_projet`) ; B, le
référent peut en « reprendre » un comme besoin du projet (non public par défaut, source notée) ; C, les besoins du projet vivent
sur 3TS avant la quête, sont versés une fois dans la quête à l'activation, puis lus en direct sur CTG.
**Activation réelle réservée à la coordination (décision de PA du 8/12, soir ; branche `quetes/activation-coordination`)** :
`/membre/projets/<id>/activer` (lien « Activer la quête… » du bloc ChangeTheGame de la fiche) : écran pré-rempli (`activation_quete` :
titre, résumé validé ou intention du cadre, nature, visibilité déduite du gradient, jamais plus ouverte ; sensible → réservée à
l'équipe), besoins à verser, parties prenantes à inscrire (référent → lead, édition → équipe, lecture → suivi) ; création par
`guild-quest-sync` `create` au nom de l'admin, puis `needs_push` et `register_push` une fois ; la base garde l'identifiant
(`enregistrer_activation_quete`, migration `20261210100000_activation_quete.sql`). Interrupteur : la seule clé `CTG_SITE_SYNC_KEY`
(`activationOuverte()`), indépendant de `CTG_PUBLICATION_AUTO` (toujours fermé). Territoires, lieux, organisations et contrat :
à recopier sur la quête tant que CTG ne les reçoit pas. Après l'activation, la fiche lit les besoins de la quête en direct.
**File « À valider » (décisions de PA du 8/12 : 1B, 2A, 3A + B ; branche `pilote/a-valider`)** : après chaque import du Pilote
(synchro et dépôt manuel), `capter_evolutions_pilote()` compare ce que le Pilote dit d'un projet qualifié avec ce qu'il en avait
vu (`pilote_vus` ; premier passage : mémorisé sans rien proposer) et range l'éditorial en propositions (`evolutions_projet`) :
synthèse (contexte de la mission → `chantiers.synthese`, corrigeable), besoin (nouvelle ligne des demandes → besoin non public),
personne (porte une tâche sans être dans l'équipe → partie prenante), lieu ou organisation cité, nouvelle tâche (retenue pour la
quête). Le mécanique (statut, échéance d'une tâche connue) passe seul (1B). Valident : le référent et la coordination (2A) ;
valider, corriger, commenter, écarter ; une synthèse remplacée est « périmée ». Bloc « À valider » de la fiche, tuile de
l'accueil (3A), page `/membre/coordination/a-valider` et compteur. Récapitulatif hebdomadaire par notification CTG (3B) : fiche
`docs/chantiers/recap-hebdo-ctg.md`, à livrer côté CTG. Gestes vers la quête (mise à jour, besoin, réunion, décision) : étape
suivante. Migration `20261210110000_evolutions_pilote.sql`, tests `supabase/tests/evolutions.sql`.
**Gestes vers la quête et rappels du lundi (suite, 8/12 ; branche `quetes/gestes-rappels`)** : pour une quête activée depuis le
site (`quete_active_du_projet`), une proposition validée peut partir sur la quête au nom de la personne (case « Aussi sur la
quête », cochée par défaut) : synthèse → mise à jour (`news`, identifiant `evolution-<id>`), besoin → besoin de la quête
(`needs_push`), personne → registre (`register_push`, niveau équipe) ; trace `ctg_envoye_le` / `ctg_erreur`. Bloc « Agir sur la
quête » : poster une mise à jour ou un besoin (`geste_quete` vérifie les droits et garde la trace) ; réunions et décisions :
**branchées le 10/12** (changethegame#100, actions `meeting` / `decision` au nom de la personne avec son jeton CTG, `ref` tiré à
l'affichage contre les doublons ; heure saisie à Bruxelles ; trace `geste_quete` types `reunion` / `decision`, migration
`20261210180000_gestes_reunions_decisions.sql`). Rappels : le lundi après 9 h (Bruxelles), `rappels_a_valider()` → action `notify` de
`guild-quest-sync` (changethegame#98 ; une notification par personne et par semaine, clé `a-valider:<semaine>:<profil>`) ;
il faut `CTG_SITE_SYNC_KEY` et `SITE_URL`. Migration `20261210120000_gestes_quete.sql`, tests `supabase/tests/gestes_quete.sql`.
**Activation par le référent (décision de PA du 8/12 : option B ; branche `quetes/activation-referent`)** : remplace « activation
réelle réservée à la coordination ». Le ou la référent·e du projet ouvre aussi `/membre/projets/<id>/activer` (mêmes conditions :
projet qualifié, cadre publié, visibilité jamais plus ouverte que le gradient) ; le site atteste `"referent": true` à
`guild-quest-sync` `create` (changethegame#96) ; la coordination est prévenue par notification CTG et garde un **veto** sur le même
écran : suspendre (`withdraw`, brouillon privé, réversible), reprendre (`update` avec la face du projet), archiver (définitif) ;
pendant un veto, plus aucun geste vers la quête. `qui_active_quete`, `chantiers.active_comme`, `quete_veto*`, `veto_quete`,
`quetes_activees`, `coordination_a_prevenir`. Migration `20261210130000_activation_referent.sql`, tests `supabase/tests/activation_referent.sql`.
**Clé du site posée le 8/12 (PA)** : `SITE_SYNC_KEY`, `SITE_SYNC_GUILD_ID` et `SITE_SYNC_ORIGINS` (`https://new.troistiers.space,
https://troistiers.space,http://localhost:4321`) côté ChangeTheGame ; `CTG_SITE_SYNC_KEY` et `SITE_URL=https://new.troistiers.space`
sur la version d'essai (Infomaniak). Activation, gestes vers la quête et rappels du lundi ouverts sur l'essai ; la version d'essai
crée de **vraies** quêtes dans la guilde (toujours sur un clic après relecture). `CTG_PUBLICATION_AUTO` n'existe plus (retiré le 10/12).
**Activation complète (changethegame#99, 9/12 ; branche `quetes/activation-complete`)** : `create` emporte le **cadre** (rubriques
de `cadre_modalites`, mode d'entrée, pressenties ; versé une fois, CTG en fait un **contrat en brouillon** au nom de qui active),
les **territoires** (ids `territories`) et les **entités** (lieux : guilde CTG, ou fiche Space2 par son `ctg_entity_id` ; organisations
GUILD / COMPANY avec leur rôle ; l'entité donne son accord sur CTG, `en_attente` sinon) ; `register_push` emporte l'intention
(tagline, CTG ne remplit qu'une intention vide) et la version du cadre acceptée (ne fait que monter). Quête activée avant :
« Verser dans la quête » (`cadre_push`, `liens_push`, une fois, noté par `noter_versement_ctg`). Ce qui n'a pas de fiche CTG reste
sur le site (listé à recopier). Point 3 (réunions, décisions) : changethegame#100, branché sur le site le 10/12.
Migration `20261210140000_activation_complete.sql`, tests `supabase/tests/activation_complete.sql`.
**Onglets de la fiche projet (demande de PA du 9/12, branche `projets/onglets-fiche`)** : `/membre/projets/<id>` en quatre onglets,
**Projet** (contenu, besoins, tâches, À valider, rejoindre, discussion), **Cadre**, **Paramètres** (validation externe, type, étape,
lieu / territoire / organisations, ChangeTheGame, résumé et enjeux, diffusion), **Accès et membres** (équipe, aperçu par niveau) ;
un onglet sans contenu pour la personne n'apparaît pas ; `?onglet=` sans JavaScript ; une ancre (`#cadre`, `#equipe`…) ouvre l'onglet
qui la contient (les redirections des formulaires n'ont pas changé).
**Carte d'une personne (demande de PA du 9/12, branche `personnes/carte`)** : un clic sur un nom (pilotage, personnes impliquées ;
liens `data-personne`) ouvre une petite fenêtre (`CartePersonne.astro`, dans `Base.astro`) : nom, accroche, présentation, photo et
lieu du profil public CTG (`profiles_public`, clé publique, 30 min en mémoire, rien dans la base), les projets **visibles par qui
regarde** où la personne apparaît (`projets_visibles` filtré), lien « Voir le profil complet sur ChangeTheGame ». `GET /api/personne/<id>` :
404 si la personne n'apparaît dans aucun projet visible (pas d'annuaire). Sans JavaScript : le lien mène au profil CTG comme avant.
Étapes : 1 captation (rattachement automatique à un chantier existant au-dessus d'un seuil de confiance, sinon salle
d'attente avec suggestion ; « Nourrir le Pilote » dans la fiche ou en accès général, signal `apport_direct` signé et
horodaté) ; 2 qualification par la coordination (champs, type, sensible = visible de la coordination seule, fusionner,
écarter ; opportunité sans porteur → « Opportunités à saisir ») ; 3 désignation (référent ou « vacant – coordination »,
parties prenantes) ; 4 publication sur 3TS par l'onglet « À publier » (le référent valide ; niveau d'affichage : sensible,
parties prenantes, membres, public) ; 5 activation d'une quête par le référent seul (veto de la coordination : suspendre,
archiver) ou la coordination, **seulement pour un chantier qualifié** ; formulaire d'activation → quête créée dans la
guilde par le MCP, visibilité choisie champ par champ selon les options de CTG ; les parties prenantes deviennent membres
de la quête (et celles ajoutées ensuite) ; 6 boucle de retour (le Pilote lit la quête, en lecture seule, et propose des
mises à jour via « À publier ») ; 7 capitalisation et clôture (quête « achevée »).
Fiche chantier : Synthèse, Mises à jour, Prochaines actions, Matière, Nourrir le Pilote, À publier, Quête CTG,
Capitalisation. Grille de permissions : section 6 du handbook (public / membre / partie prenante / référent /
coordination), résolue par les badges CTG. Décisions de PA du 8/12 : une quête créée directement dans la guilde devient
d'office un chantier (sans salle d'attente, type confirmé par la coordination) ; un seul fil de commentaires, sur la quête ;
fils de discussion réglés quête par quête (public si la quête est consultable ; privé : référent, coordination, parties
prenantes) ; un GT = une quête au long cours ; les personnes apparaissent sur la quête par défaut, informées avant.

**Le pont** : lancement une seule fois (seule copie de données d'un lieu à l'autre) : identités (alias de personnes,
entités CTG ou Space2), inventaire des trois sources, correspondance champ par champ, rapprochement des doublons (Lier,
Fusionner champ par champ, Créer, Écarter ; règles de fusion du document), tâches déplacées une fois (sans quête → prochaines
actions ; avec quête → sous-tâches de la quête par le MCP, quand la session CTG l'aura livré). Puis quotidien : plus aucune
copie ; tâches dans 3TS avant la quête, dans la quête après ; un changement repéré par le Pilote est proposé au référent
(file « À valider », phrase source), écrit dans la quête en son nom, **périmé si la quête a changé** ; tableau de
coordination unique ; contrôles de nuit (signalent, ne corrigent pas).

Ordre de travail (une branche et une PR par point) : 1 modèle de données des chantiers (+ provenance, `origine_id`, alias
des fiches fusionnées, journal des décisions de transition ; tests dans `supabase/tests`) → 2 rapprochement des identités →
3 script de rapprochement (paires Pilote / base / quête avec score ; quêtes lues par le MCP, rien écrit dans CTG) → 4 outil
de transition (coordination ; à blanc d'abord, journal, annulation par lot ; lots possibles mais pas obligatoires ; tout
chantier sort au niveau « parties prenantes »), testés sur les **deux cas tests : schémas de développement communaux** (GT,
quête à activer) **et La Louvière** (mission intime, sans quête) ; **point avec PA** (aussi après le modèle de données et la
salle d'attente) ; puis 5 déplacement des tâches et 6 quotidien (tableau de coordination, file « À valider », contrôles de
nuit). Avant les composants MCP en écriture et connecteur du handbook : structure de la table des quêtes CTG et options de
visibilité, correspondance avec le formulaire d'activation montrée à PA. **En attente de PA** : visibilité champ par champ ou
par objet, traitement par lots, date de bascule, délai d'alerte, seuil de confiance du rattachement, accompagnants et
existence des missions, « Nourrir le Pilote » général ouvert à tous les membres ou aux actifs.

**Note complémentaire au pont (décision de PA du 8/12) : le cadre pour rejoindre un chantier** (section du même nom dans
le document « Pont »). Cycle d'un projet : 1 **détection** par le Pilote (une proposition en salle d'attente, jamais un projet
consultable) → 2 **validation** par la coordination (rien n'est consultable avant ; ensuite selon le niveau d'affichage) → 3
**attribution** (référent, sinon « vacant, coordination », et premières parties prenantes) → 4 **cadre** rédigé par le référent
(on peut déjà rejoindre sur 3TS) → 5 **quête** (référent ou coordination), seulement avec un cadre publié. Un chantier est
administré par son référent ou la coordination, personne d'autre. **Cadre** versionné : intention ; modalités pour rejoindre
(qui peut entrer, attentes en temps, réunions et contributions, confidentialité et usage des contenus, durée) ; personnes
pressenties ; versé dans la quête à l'activation. **Rejoindre** (fiche 3TS ou quête CTG, même formulaire, trois étapes
obligatoires) : valider le cadre actuel, accepter les modalités actuelles, formuler son intention en une phrase. L'intention
s'affiche sous le nom de la personne (**tagline**) partout où la liste des membres apparaît ; la personne peut la modifier.
Avant la quête : cadre, demandes et intentions dans la base 3TS (demande acceptée = partie prenante) ; à l'activation : tout
déplacé une fois dans la quête (membres avec intention, version acceptée et date), avec les tâches ; ensuite : tout dans CTG
(une demande faite sur 3TS est écrite dans la quête par le MCP au nom de la personne ; 3TS lit liste et taglines en direct).
Nouveau cadre : membres prévenus et invités à accepter ; pour chacun, version acceptée et date. Site : bloc « Cadre » et bouton
« Rejoindre » sur la fiche, liste des membres avec tagline, activation refusée sans cadre publié ni référent (ou « vacant,
coordination »), tableau de coordination (demandes en attente, membres sans la dernière version). Pilote : propose un premier
jet du cadre dans « À valider » du référent, ne le publie jamais ; lit les intentions pour suggérer des rapprochements, sans
les recopier. CTG (session générique) : cadre versionné par quête, intention et version acceptée par membre, formulaire en trois
étapes (réutiliser `quest_access_requests` / `quest_access_grants`), tagline, MCP pour le site. **En attente de PA (réglages
prévus)** : demande validée par le référent ou acceptée d'office si « ouvert » (réglage par chantier, `validation` par défaut) ;
accès d'un membre qui n'accepte pas le nouveau cadre (gardé par défaut) ; longueur de l'intention : **300 caractères au plus** (décision de PA du 8/12, remplace 400).

## Niveaux de guilde ChangeTheGame (chantier Lovable du 28/11 ; formules cumulables remplacées le 3/12 par l'adhésion simplifiée)

CTG passe à des catégories cumulables : plusieurs rôles et plusieurs formules par personne, un niveau par rôle ou
formule, le plus haut l'emporte (`guild_member_level`) ; achats multiples (`user_guild_plans`) ; rôles par défaut
(observateur 1, adherent 2, actif 3 avec date de fin, effectif 3, partenaire 3, Source, fondateur) ; menu « modèle de la
guilde ». Décisions de PA du 28/11 :
- **1A, lieux en N3 partout** : toutes les formules de Trois-Tiers au niveau 3 sauf citoyen = 2 (aligné sur le badge
  « Membre lieu » = N3 de la base) ; demandé à Lovable.
- **2B, rôles actif et effectif tenus par ChangeTheGame** (attribués par les admins de la guilde) ; le site les recopie.
  Demandé à Lovable : `guild-member-profile` renvoie `roles: [{code, level, expires_at, scope_type, scope_id}]` (non
  expirés, avec code), en plus de `membership` (inchangé), `plans` et `niveau`.
- **En production côté CTG le 28/11** (vérifié dans le code : `plans`, `niveau`, `roles` ; rôle Source codé `source`) ;
  **site adapté** (branche `ctg/niveaux-cumules`) : migration `20261128190000_badges_ctg_cumules.sql` (badges `actif` et
  `effectif` N3 maître changethegame ; `synchroniser_personne` recopie tous les badges de statut : une formule active =
  un badge, plus actif / effectif **sans portée**, comme `guild_member_level` ; Financeur jamais touché), profil principal
  = `membership` (la formule la plus haute), autres formules dans `profils_ctg` ; « Adhérer » : un·e adhérent·e peut
  ajouter une autre formule (seules les siennes sont fermées). Tests : `supabase/tests/badges_ctg.sql`.

## Avant d'ouvrir les paiements réels

- Fenêtre de test (décision du 19/11) : après les essais, **désactiver le paiement en euros** de la guilde jusqu'à
  la vraie clé Stripe (sinon un vrai membre pourrait « payer » avec la carte de test).
- Nettoyer les traces de test dans la base de production : adhésion et codes du compte de test (références `sub_…`
  du mode test Stripe).
- Poser la clé `sk_live_…`, le secret du webhook réel, et `https://troistiers.space` dans `GUILD_CHECKOUT_RETURN_ORIGINS`.

Puis, dans l'ordre de la feuille de route :
notifications sortantes de CTG vers le site ; missions lues depuis les quêtes de la guilde ; carte et
observatoire depuis Space2 ; assistants et packs de tokens.

## Failles signalées dans ChangeTheGame (à vérifier sur la base de production)

- Corrigées : un membre pouvait modifier sa propre adhésion (PR #10) ; l'accès aux salons, messages, réponses,
  pièces jointes et sous-tâches n'était vérifié que par l'application (changethegame#15) ; décisions et votes, poids
  recalculé par la base (changethegame#16).
- Le « flux public des quêtes » (25/11) n'est pas une faille : `private` veut dire « absente des sites extérieurs »
  (voir « Besoins des lieux et suites »).
- Ouverte : **la clé MCP « écriture »**, qui permet aussi de distribuer de l'XP et des $CTG.

## Références

- Notes d'exploration des quatre agents (site, ChangeTheGame, Pilote fractal, configurateur) : `docs/exploration/`.
- Feuille de route et journal des décisions : https://claude.ai/artifact/3wLMoAx5LQgyuPLPZhLYeL
- Membranes, redevabilités et outils : https://claude.ai/artifact/KdfRL7MZs6nb6b2tVaAC1u
- Explorateur des membranes : https://claude.ai/artifact/6XmdSWebmAU9xtqHmDdR8e
- Carte des espaces numériques : https://claude.ai/artifact/SPdAnAbP66i1R2wwYKhFwB

## Commandes

```sh
npm install
npm run dev        # http://localhost:4321
npm test           # règles d'accès et traduction du profil CTG
npm run check      # types
npm run build && npm start
```
