import type { Appartenance, Entite, Utilisateur } from "./acces";
import { ficheCtg } from "./rejoindre";
import { chargerLieux, idLieu, space2Configure } from "./space2";

/** Libellés des natures d'entités de ChangeTheGame (entity_kind, changethegame#52). */
export const NATURES: Record<string, string> = {
  lieu: "Lieu", reseau: "Réseau", collectif: "Guilde ou collectif", fondation: "Fondation", acteur_public: "Acteur public",
  acteur_prive: "Acteur privé", cooperative: "Coopérative", association: "Association", enseignement: "Enseignement",
  partenaire_territorial: "Partenaire territorial", autre: "Organisation",
};
export const libelleNature = (e: Entite) => (e.nature ? NATURES[e.nature] ?? e.nature : e.ctg === "GUILD" ? "Guilde" : "Organisation");
/** Le libellé d'un badge d'appartenance : la catégorie réglée par la guilde si CTG la donne, sinon la nature de la fiche. */
export const libelleAppartenance = (a: Appartenance) => a.categorie?.nom ?? libelleNature(a);

export const cle = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim();

/**
 * Les lieux qui ont une fiche sur le site (Space2), par nom. ChangeTheGame ne donne pas l'identifiant Space2 d'un lieu :
 * on ne relie que sur un nom identique (accents, majuscules et ponctuation mis à part), sinon on renvoie à sa guilde.
 */
export async function fichesDesLieux(u: Utilisateur | null): Promise<Map<string, string>> {
  const veut = (u?.appartenances ?? []).some((e) => e.ctg === "GUILD" && (e.nature === "lieu" || !e.nature));
  if (!veut || !space2Configure()) return new Map();
  try {
    const { lieux, exemple } = await chargerLieux();
    if (exemple) return new Map();
    const fiches = new Map<string, string>();
    for (const l of lieux) if (l.tiers_lieu) fiches.set(cle(l.tiers_lieu), idLieu(l));
    return fiches;
  } catch {
    return new Map();
  }
}

/**
 * Où mène un badge d'appartenance : un lieu, à sa fiche sur le site si elle existe (Space2), sinon à sa guilde sur
 * ChangeTheGame ; une organisation, à sa fiche sur le site (/partenaires/<id>), qui renvoie aussi vers ChangeTheGame.
 */
export function lienEntite(e: Entite, fiches: Map<string, string>): { href: string; surSite: boolean } {
  const id = e.ctg === "GUILD" ? fiches.get(cle(e.nom)) : undefined;
  if (id) return { href: `/lieux/${encodeURIComponent(id)}`, surSite: true };
  // Une organisation (ou un collectif, un réseau) : sa fiche sur le site, page Partenaires (demande de PA du 4/12).
  if (e.ctg === "COMPANY" || (e.nature && e.nature !== "lieu")) return { href: `/partenaires/${encodeURIComponent(e.id)}`, surSite: true };
  return { href: ficheCtg(e.ctg, e.id), surSite: false };
}
