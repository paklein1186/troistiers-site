import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "yaml";

/** Photo d'en-tête d'une page publique (data/visuels.yaml), affichée par Base.astro à côté du bandeau .hero. */
export interface Visuel { fichier: string; position?: string; credit?: string }

let cache: Record<string, Visuel> | null = null;

export function chargerVisuels(chemin = resolve(process.cwd(), "data/visuels.yaml")): Record<string, Visuel> {
  if (cache) return cache;
  cache = existsSync(chemin) ? ((parse(readFileSync(chemin, "utf8")) ?? {}) as Record<string, Visuel>) : {};
  return cache;
}

/** Le visuel de la page (sans « / » final), ou null. Le nom de fichier est vérifié : pas de chemin ni de guillemet. */
export function visuelDe(pathname: string, visuels = chargerVisuels()): (Visuel & { url: string }) | null {
  const p = pathname.length > 1 ? pathname.replace(/\/+$/, "") : pathname;
  const v = visuels[p];
  if (!v || !/^[\w.-]+\.(jpe?g|png|webp)$/i.test(v.fichier)) return null;
  // Version allégée tirée par scripts/optimiser-visuels.mjs, servie quand elle existe.
  const webp = v.fichier.replace(/\.(jpe?g|png)$/i, ".webp");
  const fichier = webp !== v.fichier && existsSync(resolve(process.cwd(), "public/visuels", webp)) ? webp : v.fichier;
  return { ...v, url: `/visuels/${fichier}` };
}
