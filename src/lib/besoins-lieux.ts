/**
 * Besoins des lieux reliés à un projet (option A de PA du 8/12) : ce que chaque lieu a exprimé dans son entretien
 * Space2 (« besoins mis en avant », déjà publics dans l'annuaire de Space2), lu à l'affichage, jamais copié dans la
 * base. Le lieu relié vient de la fiche du projet (bloc « Lieu, territoire et organisations », reperes_projet).
 * Option B : le référent peut reprendre un de ces besoins comme besoin du projet (il devient alors celui du projet).
 */
import { reperesProjet } from "./base";
import { chargerLieux, idLieu, space2Configure } from "./space2";

export interface BesoinsLieu { id: string; nom: string; besoins: string[] }

export async function besoinsDesLieux(projet: string): Promise<BesoinsLieu[]> {
  if (!space2Configure()) return [];
  const r = await reperesProjet(projet);
  const ids = new Set((r?.lieux ?? []).filter((l) => l.cible === "space2_lieu" && l.id).map((l) => String(l.id)));
  if (!ids.size) return [];
  const { lieux, exemple } = await chargerLieux();
  if (exemple) return [];
  return lieux
    .filter((l) => ids.has(idLieu(l)))
    .map((l) => ({ id: idLieu(l), nom: l.tiers_lieu, besoins: (l.besoins_mis_en_avant ?? []).map((b) => String(b).trim()).filter(Boolean).slice(0, 12) }))
    .filter((l) => l.besoins.length > 0);
}

/** Texte de la précision d'un besoin repris d'un lieu (sa source reste lisible). */
export const sourceBesoinLieu = (nom: string) => `Exprimé par ${nom} dans son entretien Space2.`;
