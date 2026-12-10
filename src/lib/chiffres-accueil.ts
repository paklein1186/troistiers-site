/**
 * Chiffres de l'accueil lus dans les données (option 2A de l'audit du 10/12, décision de PA) : plus de « une
 * quarantaine de membres » écrit à la main. Un chiffre de data/contenu.yaml (`chiffres`) peut porter une `source` :
 *   - `membres_guilde` : personnes de la guilde Trois-Tiers sur ChangeTheGame (guild_members, lisible avec la clé
 *     publique de CTG ; on ne lit que le nombre, jamais les personnes) ;
 *   - `lieux_carte` : lieux recensés par Space2 dans les pays de la carte (ceux que montre /carte).
 * Si la source ne répond pas, le texte écrit dans `fort` reste affiché. Gardé 30 minutes en mémoire.
 */
import { env, guildeCtg } from "./ctg";
import { urlRestCtg } from "./prix-ctg";
import { chargerLieux, dansLesPays } from "./space2";

export interface Chiffre { fort: string; texte: string; source?: string }
type Source = "membres_guilde" | "lieux_carte";

const DUREE = 30 * 60_000;
const cache = new Map<Source, { le: number; n: number | null }>();

/** Nombre total lu dans l'en-tête Content-Range de PostgREST (« 0-0/42 » ou « *\/42 »). */
export function totalDeContentRange(v: string | null): number | null {
  const m = /\/(\d+)\s*$/.exec(v ?? "");
  return m ? Number(m[1]) : null;
}

export async function compterMembresGuilde(f: typeof fetch = fetch): Promise<number | null> {
  const cle = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  const guilde = guildeCtg();
  if (!cle || !rest || !/^[0-9a-f-]{36}$/i.test(guilde)) return null;
  const q = new URLSearchParams({ guild_id: `eq.${guilde}`, select: "user_id" });
  const r = await f(`${rest}/guild_members?${q}`, {
    method: "HEAD", headers: { apikey: cle, prefer: "count=exact", range: "0-0" }, signal: AbortSignal.timeout(5000),
  });
  if (!r.ok && r.status !== 206) throw new Error(`membres ${r.status}`);
  return totalDeContentRange(r.headers.get("content-range"));
}

export async function compterLieuxCarte(pays: string[]): Promise<number | null> {
  const { lieux, exemple } = await chargerLieux();
  return exemple ? null : lieux.filter((l) => dansLesPays(l, pays)).length;
}

async function lire(source: Source, pays: string[], maintenant: number): Promise<number | null> {
  const c = cache.get(source);
  if (c && maintenant - c.le < DUREE) return c.n;
  try {
    // L'accueil n'attend jamais plus de 4 s : au-delà, le texte écrit s'affiche (la lecture finit en arrière-plan
    // pour Space2, qui garde sa propre copie).
    const lecture = source === "membres_guilde" ? compterMembresGuilde() : compterLieuxCarte(pays);
    const n = await Promise.race([lecture, new Promise<never>((_, non) => setTimeout(() => non(new Error("trop lent")), 4000).unref?.())]);
    cache.set(source, { le: maintenant, n });
    return n;
  } catch (e) {
    console.error(`Chiffre de l'accueil (${source}) :`, e);
    return c?.n ?? null;
  }
}

/** Remplace `fort` par le nombre lu quand la source répond ; sinon garde le texte écrit. */
export function avecNombre(c: Chiffre, n: number | null): Chiffre {
  return typeof n === "number" && n > 0 ? { ...c, fort: n.toLocaleString("fr-BE") } : c;
}

export async function chiffresAccueil(chiffres: Chiffre[], pays: string[], maintenant = Date.now()): Promise<Chiffre[]> {
  return Promise.all(chiffres.map(async (c) =>
    c.source === "membres_guilde" || c.source === "lieux_carte" ? avecNombre(c, await lire(c.source, pays, maintenant)) : c));
}

export function _viderCache() { cache.clear(); }
