/**
 * Adhésion simplifiée (décision de PA du 3/12/2026, docs/adhesion/contrat-ctg.md) : une seule adhésion, 100 € par
 * personne et par an ; une entité peut payer des sièges pour plusieurs personnes. L'onboarding vit dans ChangeTheGame
 * (« Je veux rejoindre Trois-Tiers », en production depuis le 3/12) : le site ne fait plus payer lui-même, il y envoie
 * avec ?retour= (point 2 de l'audit du 3/12).
 */
const env = (k: string): string | undefined => {
  const v = process.env[k] ?? (import.meta.env?.[k] as string | undefined);
  return v === undefined || v === "" ? undefined : String(v);
};

/** Adresse de ChangeTheGame (CTG_APP_URL pour un brouillon Lovable ; sinon la production). */
export const appCtg = (): string => (env("CTG_APP_URL") ?? "https://changethegame.xyz").replace(/\/+$/, "");

/** Origine publique du site : SITE_URL si elle est réglée, sinon celle de la requête. */
export const origineSite = (url: URL): string => (env("SITE_URL") ?? url.origin).replace(/\/+$/, "");

const guilde = (): string | null => {
  const g = env("CTG_GUILD_ID");
  return g && /^[0-9a-f-]{36}$/i.test(g) ? g : null;
};

/**
 * L'adresse de l'onboarding « Je veux rejoindre Trois-Tiers » (liens.rejoindre du profil CTG quand on l'a, sinon
 * <CTG>/rejoindre/<guilde>), avec retour sur une page du site (par défaut /adherer/retour, qui relit le profil).
 * ChangeTheGame n'accepte qu'un retour en https sur le site de la guilde, un site ajouté par ses admins ou un de leurs
 * sous-domaines : en http (site en local), le retour est omis plutôt qu'envoyé pour rien. null si la guilde manque.
 */
export type Langue = "fr" | "en";

/**
 * ChangeTheGame lit ?lang=fr|en (message de la session CTG du 3/12) : chaque lien vers CTG porte la langue de la page du
 * site. Elle ne passe pas par la connexion OAuth : sur sa page de connexion, CTG prend celle du navigateur.
 */
const avecLangue = (u: URL, langue: Langue = "fr"): string => {
  u.searchParams.set("lang", langue === "en" ? "en" : "fr");
  return u.toString();
};

export function urlRejoindre(origine: string, base?: string | null, retour = "/adherer/retour?onboarding=1", siege?: string, langue: Langue = "fr"): string | null {
  const g = guilde();
  const depart = adresseCtgSure(base) ?? (g ? `${appCtg()}/rejoindre/${g}` : null);
  if (!depart) return null;
  const u = new URL(depart);
  // ?siege=<jeton> : la page « Rejoindre » active le siège et demande, pour un siège offert, qui l'on représente.
  if (siege && /^[A-Z0-9-]{4,40}$/.test(siege)) u.searchParams.set("siege", siege);
  if (origine.startsWith("https://")) u.searchParams.set("retour", `${origine}${retour}`);
  return avecLangue(u, langue);
}

/**
 * Carte bancaire, arrêt du renouvellement et factures : le portail Stripe de la guilde, ouvert par ChangeTheGame
 * (/guilds/<guilde>?cotisation=gerer). null si la guilde manque.
 */
export function urlPortailCotisation(langue: Langue = "fr"): string | null {
  const g = guilde();
  if (!g) return null;
  const u = new URL(`${appCtg()}/guilds/${g}`);
  u.searchParams.set("cotisation", "gerer");
  return avecLangue(u, langue);
}

/** Page de la guilde sur ChangeTheGame (pour lui écrire). null si la guilde manque. */
export function urlGuilde(langue: Langue = "fr"): string | null {
  const g = guilde();
  return g ? avecLangue(new URL(`${appCtg()}/guilds/${g}`), langue) : null;
}

/** Une adresse de ChangeTheGame venue de sa réponse : gardée seulement si elle est bien sur ChangeTheGame. */
export function adresseCtgSure(adresse: unknown): string | null {
  if (typeof adresse !== "string") return null;
  try {
    const u = new URL(adresse);
    return u.origin === new URL(appCtg()).origin ? u.toString() : null;
  } catch {
    return null;
  }
}

/** La fiche d'une entité sur ChangeTheGame : /guilds/<id> (lieu, guilde) ou /companies/<id> (organisation). */
export const ficheCtg = (ctg: "GUILD" | "COMPANY", id: string, langue: Langue = "fr"): string =>
  avecLangue(new URL(`${appCtg()}/${ctg === "GUILD" ? "guilds" : "companies"}/${encodeURIComponent(id)}`), langue);

/** Profil d'une personne sur ChangeTheGame. */
export const profilCtg = (id: string, langue: Langue = "fr"): string =>
  avecLangue(new URL(`${appCtg()}/users/${encodeURIComponent(id)}`), langue);
