import type { APIRoute } from "astro";
import { sommaireLlms } from "../lib/ia";
import { fichesPubliques } from "../lib/ia-pages";

// Sommaire du site pour les IA (convention llms.txt) : src/lib/ia.ts.
export const GET: APIRoute = async () =>
  new Response(sommaireLlms(await fichesPubliques()), { headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "public, max-age=3600" } });
