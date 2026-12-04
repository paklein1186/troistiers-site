/**
 * Navigation du site (audit du 1er décembre 2026, décision de PA) : cinq rubriques, chacune présentée en onglets.
 * Le menu global ne montre que les rubriques ; la barre d'onglets de la rubrique s'affiche sous l'en-tête de chaque page
 * qui en fait partie. Une page qui n'est dans aucune rubrique (accueil, adhésion, espace membre) n'a pas d'onglets.
 */
export interface Onglet { href: string; libelle: string }
export interface Rubrique {
  id: string;
  libelle: string;
  onglets: Onglet[];
  /** Pages rattachées à un onglet sans y figurer (fiches) : préfixe d'adresse → onglet allumé. */
  rattachees?: { prefixe: string; onglet: string }[];
}

export const RUBRIQUES: Rubrique[] = [
  {
    id: "accompagner", libelle: "Accompagner",
    onglets: [
      { href: "/accompagner", libelle: "Démarrer un projet" },
      { href: "/accompagner/sur-mesure", libelle: "Sur mesure" },
      { href: "/accompagner/360", libelle: "Le 360°" },
      { href: "/accompagner/accompagnants", libelle: "Accompagnant·es" },
      { href: "/instruments", libelle: "Financer et outiller" },
      { href: "/services", libelle: "Services" },
    ],
  },
  {
    id: "lieux", libelle: "Lieux",
    onglets: [
      { href: "/faire-reseau", libelle: "Faire réseau" },
      { href: "/carte", libelle: "Carte" },
      { href: "/lieux-a-soutenir", libelle: "Lieux à soutenir" },
      { href: "/observatoire", libelle: "Observatoire" },
      { href: "/lieux/presenter", libelle: "Présenter mon lieu" },
    ],
    rattachees: [{ prefixe: "/lieux/", onglet: "/carte" }],
  },
  {
    id: "apprendre", libelle: "Apprendre",
    onglets: [
      { href: "/communaute", libelle: "Communauté apprenante" },
      { href: "/tiers-a-tiers", libelle: "Tiers à Tiers" },
      { href: "/savoirs", libelle: "Savoirs" },
      { href: "/agenda", libelle: "Agenda" },
      { href: "/ressources", libelle: "Ressources" },
    ],
  },
  {
    id: "projets", libelle: "Projets",
    onglets: [{ href: "/projets", libelle: "Projets du réseau" }],
    rattachees: [{ prefixe: "/projets/", onglet: "/projets" }, { prefixe: "/missions", onglet: "/projets" }],
  },
  {
    id: "actualites", libelle: "Actualités",
    onglets: [
      { href: "/actualites", libelle: "Nouvelles du réseau" },
      { href: "/actualites/opportunites", libelle: "Appels et opportunités" },
      { href: "/actualites/capitalisation", libelle: "Capitalisation" },
    ],
    rattachees: [{ prefixe: "/actualites/", onglet: "/actualites" }],
  },
  {
    id: "trois-tiers", libelle: "Trois-Tiers",
    onglets: [
      { href: "/trois-tiers", libelle: "Mission" },
      { href: "/association", libelle: "Équipe et gouvernance" },
      { href: "/partenaires", libelle: "Partenaires" },
      { href: "/contact", libelle: "Contact" },
    ],
  },
];

/** La rubrique et l'onglet d'une adresse (null hors rubrique) : adresse exacte, puis sous-pages, puis pages rattachées. */
export function situer(chemin: string): { rubrique: Rubrique; onglet: string } | null {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  const essais: ((r: Rubrique) => string | undefined)[] = [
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
