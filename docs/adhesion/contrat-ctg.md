# Adhésion simplifiée : ce que le site attend de ChangeTheGame

Décision de PA du 3/12/2026 : une seule adhésion, 100 € par personne et par an ; une entité peut payer des sièges pour
plusieurs personnes. Handbook : https://claude.ai/artifact/4MWn7P7p18FJviZvAUkeu8 ; spec ChangeTheGame :
https://claude.ai/artifact/DKKX2iPNhWG4WNpyQry1pw. ChangeTheGame est la source de vérité des adhésions, des sièges et
des badges d'appartenance ; le site lit, affiche et recopie dans la base Trois-Tiers.

Tous les champs ci-dessous sont **facultatifs** : tant que ChangeTheGame ne les renvoie pas, le site fonctionne comme
avant et ne devine rien. À confirmer ou corriger par la session ChangeTheGame avant de les coder.

## 1. Onboarding « Je veux rejoindre Trois-Tiers »

- Adresse : `https://changethegame.xyz/rejoindre/<guild_id>?retour=<adresse encodée>`.
- Retour : `<origine du site>/adherer/retour?onboarding=1` (https, domaine du site web de la guilde ou un sous-domaine ;
  sinon ignoré). Le site relit alors le profil.
- Interrupteur du site : `ONBOARDING_CTG=true` (éteint par défaut ; éteint, `/adherer` paie la formule `adherent` avec
  un nombre de sièges par `guild-euro-checkout`, quantité `extra_persons`).

## 2. `guild-member-profile` : trois champs en plus

```ts
// Une entité : lieu, guilde ou collectif, réseau, partenaire territorial, fondation, acteur public, ONG, entreprise.
interface Entite {
  id: string;                       // identifiant CTG
  ctg: "GUILD" | "COMPANY";         // fiche : /guilds/<id> ou /companies/<id>
  type: "lieu" | "guilde" | "reseau" | "partenaire_territorial" | "fondation" | "acteur_public" | "ong" | "entreprise";
  nom: string;
  space2_id?: string | null;        // pour un lieu connu de Space2 : sa fiche sur le site (/lieux/<space2_id>)
}

appartenances?: { entite: Entite; statut: "confirme" | "en_attente" }[] | null;  // badges d'appartenance
siege?: { payeur: Entite; destination: "membres" | "tiers"; fin: string | null } | null;  // qui paie mon siège
referent?: {                                                                     // les sièges dont je suis référent
  entite: Entite;
  sieges: { payes: number; occupes: number; fin: string | null };
  espace_url?: string | null;       // mon espace référent sur ChangeTheGame
}[] | null;
```

- `appartenances` : un tableau (même vide) remplace la liste recopiée dans la base ; absent ou `null` : rien n'est touché.
- `siege` : présent (objet ou `null`) remplace le payeur recopié ; absent : rien n'est touché. Pour un siège offert à un
  tiers, le payeur n'est pas une appartenance (un GAL qui paie ne devient pas le lieu de ceux qu'il soutient).
- `membership.plan_code` vaut `adherent` pour la formule unique (profil `adherent` du site, badge de statut « Adhérent »,
  N2 dans la base). Les anciennes formules restent reconnues pour les adhésions en cours.

## 3. `guild-membership-redeem` : siège offert à un tiers

Réponse en cas de succès : `{ ok: true, destination?: "membres" | "tiers", etape_url?: string }`. Pour `tiers`, le site
renvoie vers `etape_url` (l'étape « qui je représente » ; seules les adresses de ChangeTheGame sont suivies), sinon vers
l'onboarding, sinon vers l'espace membre avec un message.

## 4. Côté site

- `src/lib/rejoindre.ts` (interrupteur, adresses), `src/lib/ctg.ts` (`adhesionDuProfil`, `utiliserCode`),
  `src/lib/appartenances.ts` (liens des badges), `src/lib/base.ts` (`recopierAdhesion`).
- Base : migration `20261203140000_adhesion_simplifiee.sql` (table `appartenances`, `personnes.payeur`,
  `recopier_adhesion`, profil `adherent` → badge « Adhérent ») ; tests `supabase/tests/adhesion_simplifiee.sql`.
