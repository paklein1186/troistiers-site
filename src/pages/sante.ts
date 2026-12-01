import type { APIRoute } from "astro";

// Vérification de l'hébergeur (Render) : répond sans mot de passe, ne dit rien d'autre que « ok ».
export const GET: APIRoute = () => new Response("ok", { headers: { "content-type": "text/plain", "cache-control": "no-store" } });
