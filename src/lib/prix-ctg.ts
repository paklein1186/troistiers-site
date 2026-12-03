/**
 * Le prix de l'adhésion, lu chez ChangeTheGame (point 2 de l'audit du 3/12 : jamais écrit dans le site).
 *
 * Les formules actives d'une guilde sont publiques chez CTG (guild_membership_plans, lecture « anon » réservée aux
 * formules actives). On les lit avec la clé publique du projet Supabase de CTG (CTG_CLE_PUBLIQUE, la clé « anon » ou
 * « publishable » : elle n'est pas secrète). Sans clé, ou si CTG ne répond pas : null, et la page dit que le montant
 * s'affiche sur ChangeTheGame. Gardé 30 minutes en mémoire.
 */
import { env, guildeCtg } from "./ctg";

export interface PrixAdhesion { montant: number; devise: string; periode: "year" | "month"; texte: string }

interface FormuleCtg { code: string; currency: string | null; billing_interval: string | null; base_amount_cents: number | null; per_seat: boolean | null }

let cache: { le: number; prix: PrixAdhesion | null } | null = null;
const DUREE = 30 * 60_000;

/** Adresse REST du projet Supabase de CTG, tirée de CTG_ISSUER (…/auth/v1). */
export function urlRestCtg(): string | null {
  const issuer = env("CTG_ISSUER");
  return issuer && /\/auth\/v1\/?$/.test(issuer) ? issuer.replace(/\/auth\/v1\/?$/, "/rest/v1") : null;
}

/** La formule de l'adhésion parmi les formules actives : celle par siège, sinon le code « adhesion » ou « adherent ». */
export function formuleAdhesion(formules: FormuleCtg[]): FormuleCtg | null {
  return formules.find((f) => f.per_seat) ?? formules.find((f) => f.code === "adhesion") ?? formules.find((f) => f.code === "adherent") ?? null;
}

export function enPrix(f: FormuleCtg): PrixAdhesion | null {
  const centimes = f.base_amount_cents;
  if (typeof centimes !== "number" || !Number.isFinite(centimes) || centimes <= 0) return null;
  const devise = (f.currency ?? "eur").toUpperCase();
  const periode = f.billing_interval === "month" ? "month" : "year";
  let somme: string;
  try {
    somme = new Intl.NumberFormat("fr-BE", { style: "currency", currency: devise, maximumFractionDigits: centimes % 100 ? 2 : 0 }).format(centimes / 100);
  } catch {
    return null;
  }
  return { montant: centimes / 100, devise, periode, texte: `${somme} par personne et par ${periode === "month" ? "mois" : "an"}` };
}

export async function prixAdhesion(f: typeof fetch = fetch, maintenant = Date.now()): Promise<PrixAdhesion | null> {
  if (cache && maintenant - cache.le < DUREE) return cache.prix;
  const cle = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  const guilde = guildeCtg();
  if (!cle || !rest || !/^[0-9a-f-]{36}$/i.test(guilde)) return null;
  try {
    const q = new URLSearchParams({ guild_id: `eq.${guilde}`, active: "eq.true", select: "code,currency,billing_interval,base_amount_cents,per_seat", order: "sort_order" });
    const r = await f(`${rest}/guild_membership_plans?${q}`, { headers: { apikey: cle }, signal: AbortSignal.timeout(5000) });
    if (!r.ok) throw new Error(`formules ${r.status}`);
    const formules = (await r.json()) as FormuleCtg[];
    const choisie = Array.isArray(formules) ? formuleAdhesion(formules) : null;
    cache = { le: maintenant, prix: choisie ? enPrix(choisie) : null };
    return cache.prix;
  } catch (e) {
    console.error("Prix de l'adhésion :", e);
    return cache?.prix ?? null;
  }
}

/** Pour les tests. */
export const viderCachePrix = () => { cache = null; };
