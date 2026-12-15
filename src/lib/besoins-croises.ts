/**
 * Besoins d'un lieu, lecture croisée (décision de PA du 14/12 : ChangeTheGame devient la source des besoins des lieux ;
 * en attendant, le site lit les deux). D'abord les besoins ouverts des quêtes de la guilde du lieu sur ChangeTheGame,
 * puis ceux exprimés dans l'entretien Space2, sans ceux qui répètent un besoin déjà sur ChangeTheGame. Rien n'est copié.
 */
import type { BesoinCtg } from "./besoins-financeurs";

export interface BesoinAffiche { texte: string; source: "ctg" | "space2" | "projet"; lien: string | null; quete: string | null }

const MOTS_VIDES = new Set(["les", "des", "une", "pour", "avec", "dans", "sur", "aux", "par", "son", "ses", "leur", "leurs", "nos", "notre", "est", "qui", "que"]);
const mots = (t: string) => new Set(t.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9 ]/g, " ")
  .split(/\s+/).filter((m) => m.length > 2 && !MOTS_VIDES.has(m)).map((m) => m.slice(0, 6)));

/** Deux besoins disent-ils la même chose ? (mots communs, coefficient de Dice ≥ 0,6, ou l'un contient l'autre) */
export function memeBesoin(a: string, b: string): boolean {
  const x = mots(a), y = mots(b);
  if (!x.size || !y.size) return false;
  let communs = 0;
  for (const m of x) if (y.has(m)) communs++;
  return communs === Math.min(x.size, y.size) || (2 * communs) / (x.size + y.size) >= 0.6;
}

export function besoinsCroises(ctg: BesoinCtg[], space2: string[]): BesoinAffiche[] {
  const sortie: BesoinAffiche[] = ctg.map((b) => ({ texte: b.titre, source: "ctg", lien: b.lien, quete: b.quete }));
  for (const t of space2) {
    if (sortie.some((b) => memeBesoin(b.texte, t))) continue;
    sortie.push({ texte: t, source: "space2", lien: null, quete: null });
  }
  return sortie;
}
