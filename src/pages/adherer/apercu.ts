import type { APIRoute } from "astro";
import { chargerCommunaute } from "../../lib/config";
import { apercuCotisation, ctgConfiguree, ErreurPaiement, jetonsValides } from "../../lib/ctg";
import { lireDemandeAdhesion } from "../../lib/demande-adhesion";
import { garderJetons, lireJetons } from "../../lib/jetons";

// « Voir le montant » sur /adherer : ChangeTheGame calcule ce qu'il y aurait à payer (sièges, code solidaire) sans rien
// réserver (guild-euro-checkout, preview: true). Il faut être connecté : le calcul se fait au nom de la personne.
const json = (corps: unknown, status = 200) =>
  new Response(JSON.stringify(corps), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });

export const POST: APIRoute = async ({ request, cookies, locals, url }) => {
  const origine = request.headers.get("origin");
  if (origine && origine !== url.origin) return json({ erreur: "origine" }, 403);
  if (!ctgConfiguree()) return json({ erreur: "paiement_ferme" }, 503);
  const jetons = locals.utilisateur ? await jetonsValides(lireJetons(cookies)) : null;
  if (!jetons) return json({ erreur: "connexion" }, 401);
  garderJetons(cookies, jetons);
  const lu = lireDemandeAdhesion(await request.formData(), chargerCommunaute());
  if ("erreur" in lu) return json({ erreur: lu.erreur }, 400);
  try {
    return json(await apercuCotisation(jetons.acces, lu.demande));
  } catch (e) {
    const code = e instanceof ErreurPaiement ? e.code : "paiement";
    if (!(e instanceof ErreurPaiement)) console.error("Aperçu de cotisation :", e);
    return json({ erreur: code }, code === "reconnexion" ? 401 : 400);
  }
};
