import type { APIRoute } from "astro";
import { chargerCommunaute } from "../../lib/config";
import { lireDemandeAdhesion } from "../../lib/demande-adhesion";
import { ctgConfiguree, demarrerCotisation, ErreurPaiement, jetonsValides } from "../../lib/ctg";
import { garderJetons, lireJetons } from "../../lib/jetons";
import { onboardingCtgActif, origineSite, urlRejoindre } from "../../lib/rejoindre";

const env = (k: string) => ((import.meta.env?.[k] as string | undefined) || process.env[k]) || undefined;
const reconnexion = "/auth/ctg?suite=/adherer";

// Bouton « Adhérer » : vérifie la demande, puis demande à ChangeTheGame d'ouvrir la page de paiement Stripe
// (compte de Trois-Tiers). Le site ne fixe jamais le montant : CTG le recalcule à partir de la formule.
export const POST: APIRoute = async ({ request, cookies, redirect, locals, url }) => {
  // Le formulaire doit venir de ce site (en plus du cookie « lax » qui l'impose déjà).
  const origine = request.headers.get("origin");
  if (origine && origine !== url.origin) return new Response("Origine refusée", { status: 403 });

  // Onboarding de ChangeTheGame ouvert (ONBOARDING_CTG) : l'adhésion se paie là-bas, plus depuis le site.
  if (onboardingCtgActif()) return redirect(urlRejoindre(origineSite(url)) ?? "/adherer", 303);
  if (!ctgConfiguree()) return redirect("/adherer?erreur=paiement_ferme");
  if (!locals.utilisateur) return redirect(reconnexion);

  const jetons = await jetonsValides(lireJetons(cookies));
  if (!jetons) return redirect(reconnexion); // session de démonstration, ou jetons périmés
  garderJetons(cookies, jetons);

  const lu = lireDemandeAdhesion(await request.formData(), chargerCommunaute());
  if ("erreur" in lu) return redirect(`/adherer?erreur=${lu.erreur}#adherent`);
  const { profil } = lu;

  const retour = `${(env("SITE_URL") ?? url.origin).replace(/\/$/, "")}/adherer/retour`;
  try {
    const page = await demarrerCotisation(jetons.acces, lu.demande, retour);
    return redirect(page, 303);
  } catch (e) {
    const codeErreur = e instanceof ErreurPaiement ? e.code : "paiement";
    console.error("Cotisation CTG :", e);
    if (codeErreur === "reconnexion") return redirect(reconnexion);
    return redirect(`/adherer?erreur=${codeErreur}#${profil}`);
  }
};
