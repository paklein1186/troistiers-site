import type { APIRoute } from "astro";
import { pagesFixes, sitemap } from "../lib/ia";
import { fichesPubliques } from "../lib/ia-pages";

export const GET: APIRoute = async () =>
  new Response(sitemap([
    ...pagesFixes().map((p) => p.chemin), ...(await fichesPubliques()).map((f) => f.chemin),
    // Version anglaise des pages fixes (src/lib/traduction.ts)
    ...pagesFixes().map((p) => (p.chemin === "/" ? "/en" : `/en${p.chemin}`)),
  ]),
    { headers: { "content-type": "application/xml; charset=utf-8", "cache-control": "public, max-age=3600" } });
