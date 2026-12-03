/**
 * Adhésion simplifiée (décision de PA du 3/12/2026, docs/adhesion/contrat-ctg.md) : une seule adhésion, 100 € par
 * personne et par an ; une entité peut payer des sièges pour plusieurs personnes. L'onboarding vit dans ChangeTheGame
 * (« Je veux rejoindre Trois-Tiers »). Interrupteur ONBOARDING_CTG, éteint par défaut : éteint, la page /adherer garde
 * le paiement depuis le site (formule « adherent » et nombre de sièges, guild-euro-checkout).
 */
const env = (k: string): string | undefined => {
  const v = process.env[k] ?? (import.meta.env?.[k] as string | undefined);
  return v === undefined || v === "" ? undefined : String(v);
};

/** L'onboarding de ChangeTheGame est-il ouvert ? (ONBOARDING_CTG=true) */
export const onboardingCtgActif = (): boolean => env("ONBOARDING_CTG") === "true";

/** Adresse de ChangeTheGame (CTG_APP_URL pour un brouillon Lovable ; sinon la production). */
export const appCtg = (): string => (env("CTG_APP_URL") ?? "https://changethegame.xyz").replace(/\/+$/, "");

/** Origine publique du site : SITE_URL si elle est réglée, sinon celle de la requête. */
export const origineSite = (url: URL): string => (env("SITE_URL") ?? url.origin).replace(/\/+$/, "");

const guilde = (): string | null => {
  const g = env("CTG_GUILD_ID");
  return g && /^[0-9a-f-]{36}$/i.test(g) ? g : null;
};

/**
 * L'adresse de l'onboarding « Je veux rejoindre Trois-Tiers », avec retour sur /adherer/retour. ChangeTheGame n'accepte
 * qu'un retour en https sur le domaine du site web de la guilde (ou un sous-domaine) : en http (site en local), le
 * retour est omis plutôt qu'envoyé pour rien. null si l'identifiant de la guilde manque.
 */
export function urlRejoindre(origine: string): string | null {
  const g = guilde();
  if (!g) return null;
  const u = new URL(`${appCtg()}/rejoindre/${g}`);
  if (origine.startsWith("https://")) u.searchParams.set("retour", `${origine}/adherer/retour?onboarding=1`);
  return u.toString();
}

/** Où mène un bouton « Adhérer » : l'onboarding de ChangeTheGame s'il est ouvert, sinon /adherer. */
export function lienAdherer(url: URL): string {
  return (onboardingCtgActif() && urlRejoindre(origineSite(url))) || "/adherer";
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
export const ficheCtg = (ctg: "GUILD" | "COMPANY", id: string): string =>
  `${appCtg()}/${ctg === "GUILD" ? "guilds" : "companies"}/${encodeURIComponent(id)}`;
