/**
 * Événements et lettre d'information : restent sur Odoo pour l'instant (décision de PA du 1er décembre 2026 ; migration
 * vers ChangeTheGame plus tard). Le site relit la page publique des événements d'Odoo (balisage schema.org « Event »)
 * et renvoie vers Odoo pour l'inscription. Adresse d'Odoo : ODOO_URL, sinon data/contenu.yaml (liens.odoo).
 */
import { chargerContenu } from "./contenu";

export interface EvenementOdoo { titre: string; debut: string; resume: string | null; ville: string | null; inscription: string }

const env = (k: string) => (import.meta.env?.[k] as string | undefined) || process.env[k] || undefined;
export const adresseOdoo = () => (env("ODOO_URL") ?? chargerContenu().liens.odoo ?? "").replace(/\/$/, "");
export const lienLettre = () => (adresseOdoo() ? `${adresseOdoo()}/newslettersub` : null);
export const lienEvenementsOdoo = () => (adresseOdoo() ? `${adresseOdoo()}/event` : null);

const entites = (s: string) =>
  s.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");
const texte = (s: string | undefined) => (s ? entites(s.replace(/<[^>]+>/g, " ")).replace(/\s+/g, " ").trim() || null : null);

/** Lit les événements à venir dans la page /event d'Odoo. Les dates d'Odoo sont en UTC. */
export function lireEvenementsOdoo(html: string, base: string): EvenementOdoo[] {
  const res: EvenementOdoo[] = [];
  const blocs = html.split(/<a\b[^>]*href="(\/event\/[a-z0-9-]+-\d+\/register)"[^>]*>/i);
  for (let i = 1; i + 1 < blocs.length; i += 2) {
    const chemin = blocs[i];
    const a = blocs[i + 1];
    if (!/schema\.org\/Event/.test(a)) continue;
    const debut = a.match(/itemprop="startDate"\s+content="([^"]+)"/)?.[1];
    const titre = texte(a.match(/itemprop="name"[^>]*>([\s\S]*?)<\//)?.[1]);
    if (!debut || !titre) continue;
    res.push({
      titre,
      debut: /[zZ]|[+-]\d\d:?\d\d$/.test(debut) ? debut : `${debut}Z`,
      resume: texte(a.match(/itemprop="description"[^>]*>([\s\S]*?)<\//)?.[1]),
      ville: texte(a.match(/itemprop="addressLocality"[^>]*>([\s\S]*?)<\//)?.[1]),
      inscription: `${base}${chemin}`,
    });
  }
  const vus = new Set<string>();
  return res.filter((e) => !vus.has(e.inscription) && vus.add(e.inscription)).sort((x, y) => x.debut.localeCompare(y.debut));
}

let cache: { quand: number; evenements: EvenementOdoo[] } | null = null;
const DUREE = 30 * 60_000;

/** Événements à venir (gardés 30 minutes) ; liste vide si Odoo ne répond pas. */
export async function evenementsOdoo(f: typeof fetch = fetch, maintenant = Date.now()): Promise<EvenementOdoo[]> {
  const base = adresseOdoo();
  if (!base) return [];
  if (cache && maintenant - cache.quand < DUREE) return cache.evenements;
  try {
    const r = await f(`${base}/event`, { signal: AbortSignal.timeout(8_000), headers: { accept: "text/html" } });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const liste = lireEvenementsOdoo(await r.text(), base).filter((e) => Date.parse(e.debut) > maintenant - 6 * 3600_000);
    cache = { quand: maintenant, evenements: liste };
    return liste;
  } catch (e) {
    console.error("Événements Odoo :", e);
    cache = { quand: maintenant - DUREE + 5 * 60_000, evenements: cache?.evenements ?? [] };
    return cache.evenements;
  }
}

const FORMAT = new Intl.DateTimeFormat("fr-BE", { timeZone: "Europe/Brussels", weekday: "long", day: "numeric", month: "long", year: "numeric" });
const HEURE = new Intl.DateTimeFormat("fr-BE", { timeZone: "Europe/Brussels", hour: "2-digit", minute: "2-digit" });
export const dateLisible = (iso: string) => `${FORMAT.format(new Date(iso))} · ${HEURE.format(new Date(iso)).replace(":", " h ")}`;
