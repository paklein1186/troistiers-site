import type { AstroGlobal } from "astro";
import { acteurConnecte } from "./acteur";
import { baseConfiguree, deposerMessage } from "./base";
import { autoriserEnvoi, estRobot, FORMULAIRES, verifier, type TypeMessage } from "./formulaires";

export interface EtatFormulaire {
  etat: "vide" | "merci" | "erreur";
  valeurs: Record<string, string>;
  erreurs: Record<string, string>;
  message?: string;
}

/** Traite l'envoi d'un formulaire de partage (POST de la page elle-même), ou prépare le formulaire vide (GET). */
export async function traiterEnvoi(Astro: AstroGlobal, type: TypeMessage): Promise<EtatFormulaire | Response> {
  const u = Astro.locals.utilisateur;
  const prerempli = { nom: u?.nom ?? "", email: u?.email?.startsWith("demo+") ? "" : u?.email ?? "" };
  if (Astro.url.searchParams.get("envoye") === "1") return { etat: "merci", valeurs: {}, erreurs: {} };
  if (Astro.request.method !== "POST") return { etat: "vide", valeurs: prerempli, erreurs: {} };

  const origine = Astro.request.headers.get("origin");
  if (origine && origine !== Astro.url.origin) return { etat: "erreur", valeurs: prerempli, erreurs: {}, message: "Envoi refusé." };
  const f = await Astro.request.formData();
  const donnees = Object.fromEntries([...f.entries()].map(([k, v]) => [k, typeof v === "string" ? v : ""]));
  const merci = () => Astro.redirect(`${Astro.url.pathname}?envoye=1`, 303);
  if (estRobot(donnees)) return merci(); // un robot croit avoir réussi ; rien n'est gardé

  const v = verifier(FORMULAIRES[type], donnees);
  if (!v.ok) return { etat: "erreur", valeurs: v.valeurs, erreurs: v.erreurs, message: "Quelques champs sont à revoir." };
  if (!baseConfiguree()) {
    return { etat: "erreur", valeurs: { ...donnees }, erreurs: {}, message: "Le formulaire n'est pas encore branché sur ce site : écrivez-nous par e-mail." };
  }
  if (!autoriserEnvoi(Astro.clientAddress ?? "inconnu")) {
    return { etat: "erreur", valeurs: { ...donnees }, erreurs: {}, message: "Trop d'envois en peu de temps. Réessayez dans un quart d'heure." };
  }
  try {
    const acteur = u ? await acteurConnecte(Astro.cookies) : null;
    await deposerMessage(type, v.saisie.nom, v.saisie.email, v.saisie.champs, acteur);
  } catch (e) {
    console.error("Formulaire de partage :", e);
    return { etat: "erreur", valeurs: { ...donnees }, erreurs: {}, message: "L'envoi n'a pas abouti. Réessayez dans un instant, ou écrivez-nous par e-mail." };
  }
  return merci();
}
