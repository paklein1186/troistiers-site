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
  /** Proposer un projet : réservé aux membres qui cotisent. */
  proposer?: boolean;
}

export interface LienMembre {
  href: string;
  libelle: string;
  /** Nombre d'éléments qui attendent dans cette file (coordination), affiché à côté du libellé. */
  n?: number;
  /** Affiché seulement quand quelque chose y attend (ancienne file, gardée le temps de la vider). */
  siNonVide?: boolean;
  /** Étape du parcours de la coordination (tableau de bord). */
  etape?: EtapeCoordination;
}
export interface SectionMembre extends LienMembre {
  id: string;
  /** Sous-pages affichées sous la section quand elle est ouverte. */
  sous?: LienMembre[];
  /** Préfixes d'adresse qui allument la section. */
  prefixes?: string[];
  /** Lien de passage entre l'espace membre et l'espace coordination (affiché à part). */
  passage?: boolean;
  /** Espace coordination : étape du parcours (voir ETAPES_COORDINATION). */
  etape?: EtapeCoordination;
  /** Une ligne sous le libellé : à quoi sert la page. */
  aide?: string;
  /** Ancien circuit (avant le 8/12), à vider puis retirer. */
  ancien?: boolean;
}

/**
 * Le parcours d'une initiative (décision de PA du 8/12) : Champs → Projets → Quêtes.
 * - Champs : ce que le Pilote détecte (signaux), visible de la coordination seule ;
 * - Projets : un champ qualifié par la coordination devient un projet, la vitrine de Trois-Tiers ;
 * - Quêtes : un projet qui a son cadre et ses référents peut devenir une quête ChangeTheGame (les référents voient
 *   d'avance les extraits synthétisés qui la nourriront).
 * Les libellés sont ici seulement : les changer ici les change dans le menu et sur le tableau de bord.
 */
export type EtapeCoordination = "boite" | "champs" | "projets" | "quetes" | "pont";
export const ETAPES_COORDINATION: Record<EtapeCoordination, { numero?: number; titre: string; explication: string }> = {
  boite: { titre: "Boîte de réception", explication: "Ce qui arrive par les formulaires du site." },
  champs: { numero: 1, titre: "Champs", explication: "Ce que le Pilote détecte : comptes rendus, mails, documents, apports. Visible de la coordination seule, jusqu'à ce qu'elle en fasse un projet." },
  projets: { numero: 2, titre: "Projets", explication: "Champs qualifiés par la coordination : la vitrine de Trois-Tiers, au niveau d'affichage choisi (parties prenantes, membres ou public)." },
  quetes: { numero: 3, titre: "Quêtes ChangeTheGame", explication: "Un projet qui a son cadre et ses référents peut devenir une quête de la guilde. Les référents voient d'avance les extraits synthétisés qui la nourriront." },
  pont: { titre: "Mise en place du pont (une seule fois)", explication: "Relier une fois pour toutes les personnes et les lieux du Pilote à leurs comptes et à leurs fiches." },
};
export const libelleEtape = (e: EtapeCoordination) => {
  const x = ETAPES_COORDINATION[e];
  return x.numero ? `${x.numero} · ${x.titre}` : x.titre;
};

/**
 * Espace coordination (demande de PA du 8/12) : une expérience à part, réservée au badge « Coordination » de la base.
 * Ses pages gardent leurs adresses ; pour la coordination, elles s'affichent avec leur propre barre latérale.
 */
export const PREFIXES_COORDINATION = ["/membre/coordination", "/membre/quetes", "/membre/revue", "/membre/projets/brouillons"];
export const estPageCoordination = (chemin: string) => {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  return PREFIXES_COORDINATION.some((p) => c === p || c.startsWith(`${p}/`));
};

/**
 * « À traiter » (option 3A de l'audit du 10/12, décision de PA) : une seule entrée du menu pour tout ce qui attend une
 * décision de la coordination, une file par onglet. Les pages gardent leurs adresses. L'ancienne « Revue » (palier 1
 * des quêtes, candidatures du lot 2) quitte le menu : elle n'apparaît que s'il y reste quelque chose à trancher.
 */
export const A_TRAITER_ACCUEIL = "/membre/coordination/a-traiter";
export const FILES_A_TRAITER: LienMembre[] = [
  { href: "/membre/coordination/champs", libelle: "Nouveaux champs", etape: "champs" },
  { href: "/membre/projets/brouillons", libelle: "Textes à valider", etape: "projets" },
  { href: "/membre/coordination/a-valider", libelle: "Évolutions du Pilote", etape: "projets" },
  { href: "/membre/coordination/demandes", libelle: "Personnes qui veulent rejoindre", etape: "projets" },
  { href: "/membre/revue", libelle: "Anciennes propositions", etape: "projets", siNonVide: true },
];

export function sectionsCoordination(): SectionMembre[] {
  const s = (id: string, href: string, libelle: string, etape: EtapeCoordination | undefined, aide: string,
    prefixes = [href], ancien = false): SectionMembre => ({ id, href, libelle, etape, aide, prefixes, ancien });
  // Allégé le 8/12 (demande de PA) : l'essentiel seulement, sans ligne d'aide (chaque page s'explique). Le Pilote 3/3
  // reste dans l'espace membre (Outils) ; les anciens circuits (quêtes à créer, missions semi-sensibles, nées sur CTG)
  // gardent leur adresse mais quittent le menu.
  return [
    { id: "membre", href: "/membre", libelle: "← Espace membre", passage: true },
    s("tableau", "/membre/coordination", "Tableau de bord", undefined, ""),
    s("messages", "/membre/coordination/messages", "Messages reçus", "boite", ""),
    { ...s("a-traiter", "/membre/coordination/a-traiter", "À traiter", undefined, "", [A_TRAITER_ACCUEIL, ...FILES_A_TRAITER.map((f) => f.href)]),
      sous: FILES_A_TRAITER },
    s("identites", "/membre/coordination/identites", "Identités", "pont", ""),
  ];
}

/** Compteurs de l'espace coordination : un nombre par file. */
export function avecCompteursCoordination(sections: SectionMembre[], compteurs: Record<string, number> | null, files: Record<string, string>): SectionMembre[] {
  return sections.map((s) => {
    if (s.sous) {
      // Une file « siNonVide » ne se montre que si on sait qu'elle n'est pas vide.
      const sous = s.sous.map((l) => (compteurs && files[l.href] ? { ...l, n: compteurs[files[l.href]] ?? 0 } : l))
        .filter((l) => !l.siNonVide || (l.n ?? 0) > 0);
      return compteurs ? { ...s, sous, n: sous.reduce((t, l) => t + (l.n ?? 0), 0) } : { ...s, sous };
    }
    return compteurs && files[s.href] ? { ...s, n: compteurs[files[s.href]] ?? 0 } : s;
  });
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
        ...(d.proposer !== false ? [{ href: "/membre/projets?proposer=1#proposer", libelle: "Proposer un projet" }] : []),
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
