/** La première moitié d'un texte, coupée à la fin d'un mot (Handbook du 3/12 : ressources à moitié floutées). */
export function moitie(texte: string): string {
  const t = texte.trim();
  if (t.length < 2) return "";
  const cible = Math.floor(t.length / 2);
  const espace = t.lastIndexOf(" ", cible);
  return t.slice(0, espace > 0 ? espace : cible).replace(/[\s,;:.]+$/, "");
}
