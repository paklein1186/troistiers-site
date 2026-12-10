/**
 * Onglets de la fiche projet (/membre/projets/<id>) : quel onglet contient quel bloc. Sert aux liens venus d'autres
 * pages et aux retours des formulaires, pour ouvrir le bon onglet même sans JavaScript (audit de l'espace membres, 10/12).
 */
export const ONGLET_DE_ANCRE: Record<string, string> = {
  cadre: "cadre",
  ctg: "parametres", nouvelles: "parametres", resume: "parametres", reperes: "parametres", type: "parametres", diffusion: "parametres",
  equipe: "acces", apercu: "acces",
};
/** Actions sans ancre propre : l'onglet où leur formulaire se trouve. */
export const ONGLET_DE_ACTION: Record<string, string> = {
  etape: "parametres", deverrouiller: "parametres", diffusion: "parametres", valider: "parametres", refuser: "parametres",
  type: "parametres", quete_ctg: "parametres", retirer_ctg: "parametres", proposer_ctg: "parametres", statut: "parametres",
};

/** Lien vers un bloc de la fiche d'un projet, avec l'onglet qui le contient. */
export function lienFiche(projet: string, ancre?: string, extra = ""): string {
  const base = `/membre/projets/${encodeURIComponent(projet)}`;
  const q = [ancre && ONGLET_DE_ANCRE[ancre] ? `onglet=${ONGLET_DE_ANCRE[ancre]}` : "", extra].filter(Boolean).join("&");
  return `${base}${q ? `?${q}` : ""}${ancre ? `#${ancre}` : ""}`;
}
