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
  /** Badge equipe ou administrateur. */
  coordination: boolean;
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
}

/** Pose les compteurs de la coordination sur les liens de ses files (rien quand ils sont inconnus). */
export function avecCompteurs(sections: SectionMembre[], compteurs: Record<string, number> | null, files: Record<string, string>): SectionMembre[] {
  if (!compteurs) return sections;
  return sections.map((s) => s.id !== "coordination" ? s : {
    ...s,
    n: Object.values(files).reduce((t, k) => t + (compteurs[k] ?? 0), 0),
    sous: s.sous?.map((l) => (files[l.href] ? { ...l, n: compteurs[files[l.href]] ?? 0 } : l)),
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
      prefixes: ["/membre/projets", "/membre/taches"],
      sous: [
        { href: "/membre/projets", libelle: "Tous les projets" },
        { href: "/membre/taches", libelle: "Mes tâches" },
        { href: "/membre/projets?proposer=1#proposer", libelle: "Proposer un projet" },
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
    d.coordination && {
      id: "coordination", href: "/membre/coordination", libelle: "Coordination",
      prefixes: ["/membre/coordination", "/membre/quetes", "/membre/revue", "/membre/pilotes", "/membre/projets/brouillons"],
      sous: [
        { href: "/membre/coordination/messages", libelle: "Messages reçus" },
        { href: "/membre/quetes/salle-attente", libelle: "Salle d'attente" },
        { href: "/membre/revue", libelle: "Revue" },
        { href: "/membre/quetes/liaison", libelle: "Quêtes à classer" },
        { href: "/membre/coordination/identites", libelle: "Identités" },
        { href: "/membre/quetes/a-publier", libelle: "À publier" },
        { href: "/membre/projets/brouillons", libelle: "Brouillons" },
        { href: "/membre/pilotes/pilote-33", libelle: "Pilote 3/3" },
      ],
    },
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
