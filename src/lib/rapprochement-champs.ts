/**
 * Rapprochement des doublons (le pont, point 3 : paires Pilote / base / quête avec un score).
 * Dans la salle d'attente des Champs, chaque champ (mission du Pilote, quête née sur ChangeTheGame, signal, proposition
 * d'un membre) est comparé aux projets qui existent déjà et aux autres champs en attente. Rien n'est décidé ici : le site
 * propose, la coordination fusionne, crée ou écarte. Rien n'est écrit chez ChangeTheGame.
 */
import { mots } from "./reprise-odoo";

/** Mots qui reviennent dans presque tous les titres et ne disent rien du sujet. */
const MOTS_GENERIQUES = new Set([
  "accompagnement", "accompagner", "mission", "missions", "projet", "projets", "quete", "quetes", "gt", "groupe", "travail",
  "trois", "tiers", "3t", "3ts", "pour", "sur", "avec", "par", "un", "une", "dans", "lieu", "lieux", "suivi", "piste",
]);

/** Racine grossière (5 premières lettres) : « communal », « communaux » et « communes » se rejoignent. */
const racine = (m: string) => (/^\d+$/.test(m) ? m : m.slice(0, 5));

/** Mots qui portent le sujet d'un titre, ramenés à leur racine. */
export function sujet(titre: string | null | undefined): string[] {
  return [...new Set(mots(titre).filter((m) => !MOTS_GENERIQUES.has(m)).map(racine))];
}

/** Le lieu et la commune qu'un titre du Pilote annonce : « La Briktrie · Enjeu (Ottignies) ». */
export function reperes(titre: string | null | undefined): { lieu: string | null; commune: string | null } {
  const t = titre ?? "";
  const morceaux = t.split(" · ").map((s) => s.trim()).filter(Boolean);
  const premier = morceaux.length > 1 ? morceaux[0] : null;
  const lieu = premier && !/^accompagnement$/i.test(premier) ? premier : morceaux.length > 2 ? morceaux[1] : null;
  const commune = /\(([^()]+)\)\s*$/.exec(t)?.[1] ?? null;
  const net = (s: string | null) => (s ? mots(s).join(" ") || null : null);
  return { lieu: net(lieu), commune: net(commune) };
}

export interface Ressemblance { score: number; raisons: string[] }

/** Ressemblance de deux titres, de 0 à 1 (coefficient de Dice sur les mots du sujet, plus le lieu et la commune). */
export function ressemblance(a: string | null | undefined, b: string | null | undefined): Ressemblance {
  const sa = sujet(a), sb = sujet(b);
  const raisons: string[] = [];
  if (!sa.length || !sb.length) return { score: 0, raisons };
  const communs = sa.filter((m) => sb.includes(m)).length;
  let score = (2 * communs) / (sa.length + sb.length);
  // Un seul mot en commun entre deux titres de plusieurs mots : trop peu pour y croire (« Texte 14 » / « Texte 41 »).
  if (communs === 1 && Math.min(sa.length, sb.length) >= 2) score *= 0.7;
  if (score >= 0.99) raisons.push("même titre");
  else if (communs) raisons.push(`${communs} mot${communs > 1 ? "s" : ""} en commun`);
  const ra = reperes(a), rb = reperes(b);
  if (ra.lieu && ra.lieu === rb.lieu) { score += 0.25; raisons.push("même lieu"); }
  if (ra.commune && ra.commune === rb.commune) { score += 0.15; raisons.push("même commune"); }
  return { score: Math.min(1, Math.round(score * 100) / 100), raisons };
}

/** En dessous, on ne propose rien : mieux vaut ne rien suggérer que suggérer faux. */
export const SEUIL_SUGGESTION = 0.5;

export interface Suggestion<T> extends Ressemblance { cible: T }

/** Les candidats les plus proches d'un titre (au plus `n`, score ≥ seuil, du plus proche au moins proche). */
export function plusProches<T extends { titre: string | null }>(titre: string | null, candidats: T[], n = 3, seuil = SEUIL_SUGGESTION): Suggestion<T>[] {
  return candidats
    .map((cible) => ({ cible, ...ressemblance(titre, cible.titre) }))
    .filter((s) => s.score >= seuil)
    .sort((x, y) => y.score - x.score)
    .slice(0, n);
}

/**
 * Pour chaque champ : le projet existant le plus proche (si le Pilote n'a pas déjà suggéré), et les autres champs en
 * attente qui parlent sans doute de la même chose (une mission du Pilote et une quête de la guilde, par exemple).
 */
export function rapprocherChamps<C extends { id: string; titre: string | null; suggestion?: string | null },
  P extends { id: string; titre: string }>(champs: C[], projets: P[]) {
  const resultat = new Map<string, { projet: Suggestion<P> | null; jumeaux: Suggestion<C>[] }>();
  for (const c of champs) {
    const projet = c.suggestion ? null : plusProches(c.titre, projets, 1)[0] ?? null;
    const jumeaux = plusProches(c.titre, champs.filter((x) => x.id !== c.id), 3, 0.6);
    resultat.set(c.id, { projet, jumeaux });
  }
  return resultat;
}
