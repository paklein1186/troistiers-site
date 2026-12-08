import type { APIRoute } from "astro";
import { acteurConnecte } from "../../../../lib/acteur";
import { estCoordination } from "../../../../lib/coordination";
import { jetonsValides } from "../../../../lib/ctg";
import { fichesCtgProches } from "../../../../lib/identites";
import { garderJetons, lireJetons } from "../../../../lib/jetons";

// Recherche de la page Identités : guildes et organisations de ChangeTheGame dont le nom ressemble à ce qui est tapé.
// Coordination seule ; lecture avec le jeton CTG de la personne, rien n'est écrit chez CTG.
export const GET: APIRoute = async ({ cookies, url, locals }) => {
  const json = (corps: unknown, status = 200) =>
    new Response(JSON.stringify(corps), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
  if (!locals.utilisateur) return json({ erreur: "connexion" }, 401);
  const acteur = await acteurConnecte(cookies);
  if (!(await estCoordination(acteur, false))) return json({ erreur: "coordination" }, 403);
  const q = (url.searchParams.get("q") ?? "").trim().slice(0, 80);
  if (q.length < 3) return json({ fiches: [] });
  const jetons = await jetonsValides(lireJetons(cookies));
  if (!jetons) return json({ erreur: "connexion" }, 401);
  garderJetons(cookies, jetons);
  try {
    return json({ fiches: await fichesCtgProches(q, jetons.acces) });
  } catch (e) {
    console.error("Identités, recherche CTG :", e);
    return json({ erreur: "ctg" }, 502);
  }
};
