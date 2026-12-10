/** La première moitié d'un texte, coupée à la fin d'un mot (Handbook du 3/12 : ressources à moitié floutées). */
export function moitie(texte: string): string {
  const t = texte.trim();
  if (t.length < 2) return "";
  const cible = Math.floor(t.length / 2);
  const espace = t.lastIndexOf(" ", cible);
  return t.slice(0, espace > 0 ? espace : cible).replace(/[\s,;:.]+$/, "");
}

/**
 * Début d'un article HTML (review d'Eveline, H9 : 20 % du contenu en accès libre). On garde des blocs entiers
 * (paragraphes, titres, listes) jusqu'à atteindre la part demandée du texte ; au moins un bloc. Le reste n'est jamais
 * envoyé au navigateur. `coupe` dit s'il reste quelque chose.
 */
export function extraitHtml(html: string, part = 0.2): { html: string; coupe: boolean } {
  const blocs = html.trim().split(/\n+(?=<(?:p|h[1-6]|ul|ol|blockquote|pre|table|figure|div|hr|img|details)\b)/i);
  const long = (h: string) => h.replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim().length;
  const total = long(html);
  if (blocs.length <= 1 || total === 0) return { html, coupe: false };
  let pris = 0;
  let n = 0;
  while (n < blocs.length && (n === 0 || pris < total * part)) {
    const suivant = long(blocs[n]);
    if (n > 0 && pris + suivant > total * part * 1.5) break; // un gros bloc ne fait pas passer tout l'article
    pris += suivant;
    n++;
  }
  // Un titre seul en fin d'extrait n'apprend rien : on le retire. Et il reste toujours une suite réservée.
  while (n > 1 && /^<h[1-6]\b/i.test(blocs[n - 1])) n--;
  n = Math.min(n, blocs.length - 1);
  return { html: blocs.slice(0, n).join("\n"), coupe: true };
}
