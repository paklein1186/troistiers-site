import type { APIRoute } from "astro";
import { chargerCommunaute } from "../../../lib/config";
import { niveauAcces } from "../../../lib/acces";
import { jetonsValides } from "../../../lib/ctg";
import { garderJetons, lireJetons } from "../../../lib/jetons";
import { chercherLieuxEntretien, enquetesEntretien, space2Configure } from "../../../lib/space2";

// Relais du navigateur vers Space2 pour l'autocomplétion du lieu (?q=) et les enquêtes d'un lieu (?lieu_id=) :
// le jeton ChangeTheGame reste côté serveur. Réservé aux personnes qui peuvent nourrir un lieu.
const json = (corps: unknown, status = 200) =>
  new Response(JSON.stringify(corps), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" } });

export const GET: APIRoute = async ({ url, locals, cookies }) => {
  const u = locals.utilisateur;
  if (!u || niveauAcces(chargerCommunaute(), u, "nourrir_lieu") === "aucun") return json({ erreur: "non autorisé" }, 403);
  const jetons = await jetonsValides(lireJetons(cookies));
  if (!jetons || !space2Configure()) return json({ erreur: "connexion ChangeTheGame nécessaire" }, 401);
  garderJetons(cookies, jetons);
  try {
    const lieuId = (url.searchParams.get("lieu_id") ?? "").slice(0, 100);
    if (lieuId) return json({ campagnes: await enquetesEntretien(jetons.acces, lieuId) });
    const q = (url.searchParams.get("q") ?? "").trim().slice(0, 100);
    return json({ lieux: q.length >= 2 ? await chercherLieuxEntretien(jetons.acces, q) : [] });
  } catch (e) {
    console.error("Entretien (recherche) :", e);
    return json({ erreur: "L'assistant du réseau ne répond pas" }, 502);
  }
};
