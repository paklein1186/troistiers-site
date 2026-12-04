import type { APIRoute } from "astro";
import { mdDe, pagesFixes, urlSite } from "../lib/ia";
import { fichesPubliques } from "../lib/ia-pages";

// Tout le contenu public en un seul fichier Markdown : chaque page publique, mise bout à bout (gardé une heure).
let cache: { quand: number; texte: string } | null = null;

export const GET: APIRoute = async ({ url }) => {
  if (!cache || Date.now() - cache.quand > 3600_000) {
    const chemins = [...pagesFixes().map((p) => p.chemin), ...(await fichesPubliques()).map((f) => f.chemin)].slice(0, 600); // plafond relevé avec les savoirs (~130 articles)
    const morceaux: string[] = [];
    for (let i = 0; i < chemins.length; i += 6) {
      const lot = await Promise.all(chemins.slice(i, i + 6).map(async (c) => {
        try {
          const r = await fetch(`${url.origin}${mdDe(c)}`, { signal: AbortSignal.timeout(20_000) });
          return r.ok ? await r.text() : null;
        } catch {
          return null;
        }
      }));
      morceaux.push(...lot.filter((t): t is string => !!t));
    }
    cache = { quand: Date.now(), texte: `# Trois-Tiers : contenu public complet\n\n> Toutes les pages publiques de ${urlSite()}, en Markdown. Sommaire : ${urlSite()}/llms.txt\n\n` + morceaux.join("\n\n---\n\n") };
  }
  return new Response(cache.texte, { headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=3600" } });
};
