import type { APIRoute } from "astro";
import { acteurConnecte } from "../../../../lib/acteur";
import { estCoordination } from "../../../../lib/coordination";
import { jetonsValides } from "../../../../lib/ctg";
import { creerTerritoireCtg, lireNouveauTerritoire } from "../../../../lib/identites";
import { garderJetons, lireJetons } from "../../../../lib/jetons";

// « Créer ce territoire sur ChangeTheGame » (demande de PA du 9/12) : depuis la recherche de fiches (Identités, fiche d'un
// projet), quand le territoire n'existe pas encore. Mêmes champs que le formulaire de CTG ; création au nom de la personne
// (son jeton CTG), qui devient créatrice et gardienne du territoire. Coordination seule. La page relie ensuite le nom.
export const POST: APIRoute = async ({ cookies, request, url, locals }) => {
  const json = (corps: unknown, status = 200) =>
    new Response(JSON.stringify(corps), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });
  const origine = request.headers.get("origin");
  if (origine && origine !== url.origin) return json({ erreur: "origine" }, 403);
  if (!locals.utilisateur) return json({ erreur: "connexion" }, 401);
  const acteur = await acteurConnecte(cookies);
  if (!(await estCoordination(acteur, false))) return json({ erreur: "Réservé à la coordination." }, 403);
  const t = lireNouveauTerritoire(await request.json().catch(() => ({})));
  if (!t) return json({ erreur: "Vérifiez le nom, le niveau et la granularité." }, 400);
  const jetons = await jetonsValides(lireJetons(cookies));
  if (!jetons) return json({ erreur: "Reconnectez-vous à ChangeTheGame." }, 401);
  garderJetons(cookies, jetons);
  try {
    return json({ fiche: await creerTerritoireCtg(jetons.acces, t) });
  } catch (e) {
    console.error("Création de territoire CTG :", e);
    return json({ erreur: (e as Error).message }, 502);
  }
};
