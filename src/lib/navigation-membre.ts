/**
 * Navigation de l'espace membre (audit du 1er décembre 2026, étape 3) : une barre latérale commune à toutes les pages
 * /membre/*, au lieu d'onglets propres à l'accueil et de liens éparpillés. Chaque section n'apparaît que si elle est
 * ouverte à la personne ; la base Trois-Tiers reste seule juge de ce qu'on peut faire dans chaque page.
 */
export interface DroitsMembre {
  /** Espace « nourrir_lieu » de communaute.yaml. */
  lieu: boolean;
  /** Espace « bibliotheque ». */
  bibliotheque: boolean;
  /** Base Trois-Tiers branchée. */
  projets: boolean;
  /** Au moins un outil ouvert (groupe « outil »). */
  outils: boolean;
  /** Badge « Coordination » de la base Trois-Tiers (N5) : ouvre l'espace coordination. */
  coordination: boolean;
  /** Badge equipe ou administrateur (CTG) sans être de la coordination : revue, brouillons et Pilote 3/3 sous Projets. */
  equipe?: boolean;
}

export interface LienMembre {
  href: string;
  libelle: string;
  /** Nombre d'éléments qui attendent dans cette file (coordination), affiché à côté du libellé. */
  n?: number;
}
export interface SectionMembre extends LienMembre {
  id: string;
  /** Sous-pages affichées sous la section quand elle est ouverte. */
  sous?: LienMembre[];
  /** Préfixes d'adresse qui allument la section. */
  prefixes?: string[];
  /** Lien de passage entre l'espace membre et l'espace coordination (affiché à part). */
  passage?: boolean;
}

/**
 * Espace coordination (demande de PA du 8/12) : une expérience à part, réservée au badge « Coordination » de la base.
 * Ses pages gardent leurs adresses ; pour la coordination, elles s'affichent avec leur propre barre latérale.
 */
export const PREFIXES_COORDINATION = ["/membre/coordination", "/membre/quetes", "/membre/revue", "/membre/pilotes", "/membre/projets/brouillons"];
export const estPageCoordination = (chemin: string) => {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  return PREFIXES_COORDINATION.some((p) => c === p || c.startsWith(`${p}/`));
};

export function sectionsCoordination(): SectionMembre[] {
  const s = (id: string, href: string, libelle: string, prefixes = [href]): SectionMembre => ({ id, href, libelle, prefixes });
  return [
    { id: "membre", href: "/membre", libelle: "← Espace membre", passage: true },
    s("tableau", "/membre/coordination", "Tableau de bord"),
    s("messages", "/membre/coordination/messages", "Messages reçus"),
    s("salle", "/membre/quetes/salle-attente", "Salle d'attente"),
    s("revue", "/membre/revue", "Revue"),
    s("liaison", "/membre/quetes/liaison", "Quêtes à classer"),
    s("a-publier", "/membre/quetes/a-publier", "À publier"),
    s("brouillons", "/membre/projets/brouillons", "Brouillons"),
    s("identites", "/membre/coordination/identites", "Identités"),
    s("pilotes", "/membre/pilotes/pilote-33", "Pilote 3/3", ["/membre/pilotes"]),
  ];
}

/** Compteurs de l'espace coordination : un nombre par file. */
export function avecCompteursCoordination(sections: SectionMembre[], compteurs: Record<string, number> | null, files: Record<string, string>): SectionMembre[] {
  if (!compteurs) return sections;
  return sections.map((s) => (files[s.href] ? { ...s, n: compteurs[files[s.href]] ?? 0 } : s));
}

/** Pose le total de ce qui attend la coordination sur le lien vers son espace (rien quand il est inconnu). */
export function avecCompteurs(sections: SectionMembre[], compteurs: Record<string, number> | null, files: Record<string, string>): SectionMembre[] {
  if (!compteurs) return sections;
  return sections.map((s) => s.id !== "coordination" ? s : {
    ...s,
    n: Object.values(files).reduce((t, k) => t + (compteurs[k] ?? 0), 0),
  });
}

export function sectionsMembre(d: DroitsMembre): SectionMembre[] {
  const s: (SectionMembre | false)[] = [
    { id: "accueil", href: "/membre", libelle: "Accueil" },
    d.lieu && {
      id: "lieu", href: "/membre?onglet=lieu", libelle: "Mon lieu",
      prefixes: ["/membre/entretien"],
      sous: [{ href: "/membre/entretien", libelle: "Entretien et enquêtes" }],
    },
    d.projets && {
      id: "projets", href: "/membre/projets", libelle: "Projets",
      prefixes: ["/membre/projets", "/membre/taches", ...(d.equipe && !d.coordination ? ["/membre/revue", "/membre/pilotes"] : [])],
      sous: [
        { href: "/membre/projets", libelle: "Tous les projets" },
        { href: "/membre/taches", libelle: "Mes tâches" },
        { href: "/membre/projets?proposer=1#proposer", libelle: "Proposer un projet" },
        ...(d.equipe && !d.coordination ? [
          { href: "/membre/revue", libelle: "Revue" },
          { href: "/membre/projets/brouillons", libelle: "Brouillons" },
          { href: "/membre/pilotes/pilote-33", libelle: "Pilote 3/3" },
        ] : []),
      ],
    },
    d.bibliotheque && {
      id: "bibliotheque", href: "/membre/bibliotheque", libelle: "Bibliothèque",
      prefixes: ["/membre/bibliotheque"],
      sous: [
        { href: "/membre/bibliotheque", libelle: "Interroger" },
        { href: "/membre/bibliotheque/contribuer", libelle: "Contribuer" },
        { href: "/membre/bibliotheque/packs", libelle: "Acheter des questions" },
      ],
    },
    d.outils && { id: "outils", href: "/membre?onglet=outils", libelle: "Outils" },
    { id: "compte", href: "/membre?onglet=compte", libelle: "Mon adhésion" },
    d.coordination && { id: "coordination", href: "/membre/coordination", libelle: "Espace coordination →", passage: true },
  ];
  return s.filter((x): x is SectionMembre => Boolean(x));
}

/** La section allumée pour une adresse (chemin + ?onglet=) ; le préfixe le plus long l'emporte. */
export function sectionActive(sections: SectionMembre[], chemin: string, onglet: string | null): string | null {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  if (c === "/membre") {
    if (onglet && sections.some((s) => s.id === onglet)) return onglet;
    if (onglet === "codes") return "compte";
    return onglet === "projets" ? "projets" : onglet === "bibliotheque" ? "bibliotheque" : "accueil";
  }
  let meilleur: { id: string; n: number } | null = null;
  for (const s of sections) {
    for (const p of s.prefixes ?? []) {
      if ((c === p || c.startsWith(`${p}/`)) && (!meilleur || p.length > meilleur.n)) meilleur = { id: s.id, n: p.length };
    }
  }
  return meilleur?.id ?? null;
}

/** Le lien de sous-page allumé : adresse exacte d'abord, puis la plus longue qui la contient. */
export function sousActif(section: SectionMembre | undefined, chemin: string): string | null {
  if (!section?.sous) return null;
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  const sans = (h: string) => h.split(/[?#]/)[0];
  const exact = section.sous.find((l) => sans(l.href) === c && !l.href.includes("?"));
  if (exact) return exact.href;
  const candidats = section.sous.filter((l) => !l.href.includes("?") && c.startsWith(`${sans(l.href)}/`));
  candidats.sort((a, b) => b.href.length - a.href.length);
  return candidats[0]?.href ?? null;
}
