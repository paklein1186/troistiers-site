// Filets de sécurité sur les nouvelles du Pilote (contrat 1.2), appliqués à l'affichage, quoi que l'export envoie.
// 1. Aucun lien ni code de visio (Zoom, Meet, Teams…) ne s'affiche : la ligne qui en contient un est retirée.
// 2. Un titre qui ressemble à une étiquette interne (« · annonce du 11/12 (Facebook, LinkedIn…) », « · rappel J-2 »)
//    est remplacé par le début du résumé, ou à défaut par le titre débarrassé de l'étiquette.
import type { Communication } from "./base";

const HOTES_VISIO = /(?:^|[\s/.(<"'])(?:[\w-]+\.)*(?:zoom\.us|zoom\.com|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|whereby\.com|meet\.jit\.si|webex\.com|gotomeeting\.com|meet\.goto\.com)\b/i;
const CODES_VISIO = /\b(?:id\s+de\s+(?:la\s+)?r[ée]union|meeting\s+id|code\s+(?:secret|d['’]acc[èe]s|de\s+la\s+r[ée]union)|passcode|mot\s+de\s+passe)\s*:/i;

/** Retire chaque ligne qui contient un lien ou un code de visio ; resserre les lignes vides laissées derrière. */
export function sansVisio(texte: string | null): string | null {
  if (!texte) return texte;
  const lignes = texte.split("\n").filter((l) => !HOTES_VISIO.test(l) && !CODES_VISIO.test(l));
  return lignes.join("\n").replace(/\n{3,}/g, "\n\n").trim() || null;
}

const lienVisio = (url: string | null | undefined) => !!url && HOTES_VISIO.test(" " + url);

// Étiquettes internes : « · annonce du 11/12 », « · rappel J-2 », « · rappel du jour J », liste de canaux entre parenthèses.
const ETIQUETTE = /\s*·\s*(?:annonce|rappel|relance|post|publication|version)\b[^·]*$/i;
const CANAUX = /\s*\((?:[^()]*\b(?:facebook|linkedin|instagram|whatsapp|substack|newsletter|forum|story)\b[^()]*)\)\s*$/i;

export function titreInterne(titre: string): boolean {
  return ETIQUETTE.test(titre) || CANAUX.test(titre);
}

/** Première phrase du résumé, au plus `max` caractères, coupée sur un mot. */
function debutResume(resume: string | null, max = 110): string | null {
  const r = (resume || "").replace(/\s+/g, " ").trim();
  if (!r) return null;
  // Une phrase trop courte (« C'est aujourd'hui ! ») ne fait pas un titre : on prend aussi la suivante.
  const phrase = (r.match(/^.{25,}?[.!?](?=\s|$)/) || [r])[0];
  if (phrase.length <= max) return phrase.replace(/[.]$/, "");
  return r.slice(0, max).replace(/\s+\S*$/, "") + "…";
}

export function titrePublic(titre: string, resume: string | null): string {
  if (!titreInterne(titre)) return titre;
  return debutResume(resume) || titre.replace(CANAUX, "").replace(ETIQUETTE, "").trim() || titre;
}

export function nettoyerCommunication(c: Communication): Communication {
  const resume = sansVisio(c.resume);
  return {
    ...c,
    titre: titrePublic(c.titre, resume),
    texte: sansVisio(c.texte),
    resume,
    lien: lienVisio(c.lien) ? null : c.lien,
    liens: (c.liens || []).filter((l) => !lienVisio(l.url)),
  };
}
