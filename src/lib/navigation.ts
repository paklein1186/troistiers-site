/**
 * Navigation du site (audit du 1er décembre 2026, réordonnée le 10/12 d'après la review d'Eveline) : sept rubriques, chacune présentée en onglets.
 * Le menu global ne montre que les rubriques ; la barre d'onglets de la rubrique s'affiche sous l'en-tête de chaque page
 * qui en fait partie. Une page qui n'est dans aucune rubrique (accueil, adhésion, espace membre) n'a pas d'onglets.
 */
export interface Onglet { href: string; libelle: string }
export interface Rubrique {
  id: string;
  libelle: string;
  onglets: Onglet[];
  /** Pages rattachées à un onglet sans y figurer (fiches) : préfixe d'adresse → onglet allumé. */
  /** avant : la page rattachée l'emporte sur les sous-pages d'un onglet d'une autre rubrique. */
  rattachees?: { prefixe: string; onglet: string; avant?: boolean }[];
}

// Ordre du menu (review d'Eveline du 10/12) : Lieux en premier, Adhérer ferme le menu (bouton de Base.astro).
export const RUBRIQUES: Rubrique[] = [
  {
    id: "lieux", libelle: "Lieux",
    onglets: [
      { href: "/carte", libelle: "Carte" },
      { href: "/lieux-a-soutenir", libelle: "À soutenir" },
      { href: "/lieux/presenter", libelle: "Présenter mon lieu" },
      { href: "/observatoire", libelle: "Observatoire" },
    ],
    rattachees: [{ prefixe: "/lieux/besoins", onglet: "/lieux-a-soutenir", avant: true }, { prefixe: "/lieux/", onglet: "/carte" }],
  },
  {
    id: "accompagner", libelle: "Accompagner",
    onglets: [
      { href: "/accompagner", libelle: "Démarrer un projet" },
      { href: "/accompagner/sur-mesure", libelle: "Accompagnement sur mesure" },
      { href: "/accompagner/360", libelle: "Parcours en 10 étapes" },
      { href: "/instruments", libelle: "Financer et outiller" },
      { href: "/services", libelle: "Tarifs" },
    ],
  },
  {
    id: "apprendre", libelle: "Apprendre",
    onglets: [
      { href: "/communaute", libelle: "Communauté apprenante" },
      { href: "/savoirs", libelle: "Savoirs" },
      { href: "/agent-space2", libelle: "Agent Space2" },
      { href: "/actualites/capitalisation", libelle: "Capitalisation" },
    ],
    rattachees: [{ prefixe: "/ressources", onglet: "/savoirs" },
      // Comptes rendus Tiers à Tiers rangés dans les Savoirs (H9, 10/12) ; /tiers-a-tiers seul reste dans Événements.
      { prefixe: "/tiers-a-tiers/", onglet: "/savoirs", avant: true }],
  },
  {
    id: "outils", libelle: "Outils partagés",
    onglets: [
      { href: "/faire-reseau", libelle: "Faire réseau" },
      { href: "/actualites/opportunites", libelle: "Appels et opportunités" },
    ],
  },
  {
    // Retour de Yan (15/12), accord de PA : les nouvelles quittent Apprendre et rejoignent l'agenda, les Tiers à Tiers
    // et les expéditions, dans une rubrique « Actualités » (id `evenements` gardé).
    id: "evenements", libelle: "Actualités",
    onglets: [
      { href: "/actualites", libelle: "Nouvelles du réseau" },
      { href: "/agenda", libelle: "Agenda" },
      { href: "/tiers-a-tiers", libelle: "Tiers à Tiers" },
      { href: "/expeditions", libelle: "Expéditions" },
    ],
    rattachees: [{ prefixe: "/actualites/", onglet: "/actualites" }],
  },
  {
    id: "trois-tiers", libelle: "Trois-Tiers",
    onglets: [
      { href: "/trois-tiers", libelle: "Mission" },
      { href: "/association", libelle: "Équipe et gouvernance" },
      { href: "/accompagner/accompagnants", libelle: "Accompagnant·es" },
      { href: "/partenaires", libelle: "Partenaires" },
      { href: "/projets", libelle: "Projets" },
    ],
    rattachees: [{ prefixe: "/projets/", onglet: "/projets" }, { prefixe: "/missions", onglet: "/projets" }],
  },
  {
    id: "contact", libelle: "Contact",
    onglets: [{ href: "/contact", libelle: "Contact" }],
  },
];

/** La rubrique et l'onglet d'une adresse (null hors rubrique) : adresse exacte, puis sous-pages, puis pages rattachées. */
export function situer(chemin: string): { rubrique: Rubrique; onglet: string } | null {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  const essais: ((r: Rubrique) => string | undefined)[] = [
    (r) => (r.rattachees ?? []).find((a) => a.avant && c.startsWith(a.prefixe))?.onglet,
    (r) => r.onglets.find((o) => o.href === c)?.href,
    (r) => r.onglets.find((o) => c.startsWith(`${o.href}/`))?.href,
    (r) => (r.rattachees ?? []).find((a) => c.startsWith(a.prefixe))?.onglet,
  ];
  for (const essai of essais) {
    for (const r of RUBRIQUES) {
      const onglet = essai(r);
      if (onglet) return { rubrique: r, onglet };
    }
  }
  return null;
}

/** Adresse d'entrée d'une rubrique (son premier onglet). */
export const entree = (r: Rubrique) => r.onglets[0].href;
