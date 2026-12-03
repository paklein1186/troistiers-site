import type { Entite, Utilisateur } from "./acces";
import { ficheCtg } from "./rejoindre";
import { chargerLieux, idLieu, space2Configure } from "./space2";

/** Libellés des types d'entités de ChangeTheGame (adhésion simplifiée du 3/12). */
export const TYPES_ENTITE: Record<string, string> = {
  lieu: "Lieu", guilde: "Guilde ou collectif", reseau: "Réseau", partenaire_territorial: "Partenaire territorial",
  fondation: "Fondation", acteur_public: "Acteur public", ong: "ONG", entreprise: "Entreprise", entite: "Entité",
};

/** Les lieux qui ont une fiche sur le site (Space2 : carte, Lieux à soutenir) ; vide si Space2 ne répond pas. */
export async function lieuxAvecFiche(u: Utilisateur | null): Promise<Set<string>> {
  const veut = [...(u?.appartenances ?? []), ...(u?.payeur ? [u.payeur] : [])].some((e) => e.space2_id);
  if (!veut || !space2Configure()) return new Set();
  try {
    const { lieux, exemple } = await chargerLieux();
    return exemple ? new Set() : new Set(lieux.map(idLieu));
  } catch {
    return new Set();
  }
}

/**
 * Où mène un badge d'appartenance : un lieu, à sa fiche sur le site si elle existe (Space2), sinon à sa guilde sur
 * ChangeTheGame ; une organisation, à sa fiche sur ChangeTheGame.
 */
export function lienEntite(e: Entite, fiches: Set<string>): { href: string; surSite: boolean } {
  if (e.space2_id && fiches.has(e.space2_id)) return { href: `/lieux/${encodeURIComponent(e.space2_id)}`, surSite: true };
  return { href: ficheCtg(e.ctg, e.id), surSite: false };
}
