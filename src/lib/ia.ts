/**
 * Lisibilité par les IA (demande de PA du 1er décembre 2026) : convention llms.txt.
 *   /llms.txt        sommaire du site pour les IA (titres, descriptions, liens vers les versions Markdown) ;
 *   /llms-full.txt   tout le contenu public en un seul fichier Markdown ;
 *   /<page>.md       chaque page publique en Markdown (« /accompagner.md », « /index.md » pour l'accueil) ;
 *   /sitemap.xml, /robots.txt.
 * Les versions Markdown sont produites à partir des pages elles-mêmes, vues par un visiteur anonyme : elles restent à
 * jour et ne montrent jamais rien de réservé aux membres. Seules les pages publiques de la liste ci-dessous en ont une.
 * Indexation : fermée tant que INDEXATION_OUVERTE n'est pas « true » (à ouvrir le jour de la mise en ligne).
 */
import TurndownService from "turndown";
import { RUBRIQUES } from "./navigation";

const env = (k: string) => (import.meta.env?.[k] as string | undefined) || process.env[k] || undefined;
export const urlSite = () => (env("SITE_URL") ?? "https://troistiers.space").replace(/\/$/, "");
export const indexationOuverte = () => env("INDEXATION_OUVERTE") === "true";

export interface PagePublique { chemin: string; titre: string; description: string; rubrique: string }

/** Les pages publiques fixes, dans l'ordre du menu. */
export function pagesFixes(): PagePublique[] {
  const pages: PagePublique[] = [
    { chemin: "/", titre: "Accueil", description: "Trois-Tiers en bref : qui nous sommes, à qui nous nous adressons, trois façons d'agir.", rubrique: "Trois-Tiers" },
  ];
  for (const r of RUBRIQUES) for (const o of r.onglets) pages.push({ chemin: o.href, titre: o.libelle, description: DESCRIPTIONS[o.href] ?? "", rubrique: r.libelle });
  pages.push({ chemin: "/adherer", titre: "Adhérer", description: DESCRIPTIONS["/adherer"], rubrique: "Trois-Tiers" });
  pages.push({ chemin: "/mentions-legales", titre: "Mentions légales et confidentialité", description: DESCRIPTIONS["/mentions-legales"], rubrique: "Trois-Tiers" });
  return pages;
}

const DESCRIPTIONS: Record<string, string> = {
  "/accompagner": "Démarrer un projet de lieu : premier appel gratuit, Fresque des Tiers-Lieux, accompagnement sur mesure.",
  "/accompagner/sur-mesure": "Comment se passe un accompagnement sur mesure : étapes, formes, approche co-construite, partenariat avec la Wallonie.",
  "/accompagner/360": "Le portefeuille d'accompagnement 360° : sociosphère, technosphère, biosphère.",
  "/accompagner/accompagnants": "Le réseau des accompagnant·es des lieux de Trois-Tiers, leurs rôles et parcours.",
  "/instruments": "Financer un lieu (plan de financement croisé), sécuriser son foncier, et les outils ouverts aux lieux.",
  "/services": "L'offre de services de Trois-Tiers, à part de l'adhésion : autodiagnostic, diagnostic accompagné, scan de territoire, accompagnement, expéditions, questions supplémentaires à la bibliothèque.",
  "/carte": "La carte et la liste des lieux du réseau en Belgique.",
  "/lieux-a-soutenir": "Les lieux et les projets qui cherchent un soutien, et ce dont ils ont besoin.",
  "/observatoire": "L'observatoire des lieux : chiffres agrégés par région.",
  "/faire-reseau": "Ce que les lieux mettent en commun : emplois partagés, activation territoriale, journées portes ouvertes, financements communs.",
  "/lieux/presenter": "Présenter son lieu pour entrer dans le réseau et sur la carte.",
  "/communaute": "La communauté apprenante des lieux à haute valeur ajoutée territoriale : formats, programmes en cours.",
  "/tiers-a-tiers": "Les rendez-vous mensuels Tiers à Tiers et leurs articles de synthèse.",
  "/expeditions": "Les expéditions apprenantes du réseau, dont le voyage d'études Spaces for Life en France (mai 2027, Erasmus+).",
  "/savoirs": "Les savoirs de Trois-Tiers : fiches de capitalisation, comptes rendus des rencontres Tiers à Tiers, boîte à outils, notes de lecture et publications sur les lieux à haute valeur ajoutée territoriale (début en libre accès, texte complet pour les membres).",
  "/agent-space2": "L'agent Space2 : un assistant qui répond aux questions à partir de ce que les lieux et les membres de Trois-Tiers ont partagé ; une question d'essai avec un compte gratuit, 50 par mois avec l'adhésion.",
  "/agenda": "Les rendez-vous du réseau, à venir et passés (relus sur la plateforme d'événements), et les inscriptions.",
  "/projets": "Les projets, missions et groupes de travail du réseau.",
  "/actualites": "Les nouvelles du réseau Trois-Tiers.",
  "/actualites/opportunites": "Appels à projets et opportunités pour les lieux (liste réservée aux membres).",
  "/actualites/capitalisation": "Les fiches de capitalisation de Trois-Tiers, en libre accès.",
  "/trois-tiers": "La mission, le cap et l'origine de Trois-Tiers.",
  "/association": "L'équipe, l'organe d'administration et la gouvernance de Trois-Tiers asbl, et comment rejoindre l'équipe.",
  "/mentions-legales": "Mentions légales et confidentialité : éditeur (Trois-Tiers asbl), hébergement, licences, données personnelles traitées, cookies et droits des personnes.",
  "/partenaires": "Les partenaires de Trois-Tiers : financements (SPW Ruralité, Erasmus+), partenaires territoriaux et réseaux de tiers-lieux.",
  "/contact": "Écrire à Trois-Tiers, demander un premier appel.",
  "/adherer": "Adhérer à Trois-Tiers : 100 € par personne et par an, ou des sièges payés par une organisation pour plusieurs personnes.",
};

/** Préfixes des fiches publiques (pages dynamiques) qui ont aussi une version Markdown. */
const PREFIXES_PUBLICS = ["/tiers-a-tiers/", "/savoirs/", "/actualites/", "/projets/", "/lieux/", "/agenda/"];
const INTERDITS = /^\/(membre|admin|connexion|deconnexion|auth|outils|space2|proposer|code|adherer\/|api)(\/|$)/;

/** Une adresse a-t-elle une version Markdown ? (liste blanche : jamais l'espace membre ni l'administration) */
export function estPagePublique(chemin: string): boolean {
  const c = chemin.length > 1 ? chemin.replace(/\/+$/, "") : chemin;
  if (INTERDITS.test(c) || c.includes("..")) return false;
  if (pagesFixes().some((p) => p.chemin === c)) return true;
  return PREFIXES_PUBLICS.some((p) => c.startsWith(p) && /^[\w./~:-]+$/.test(c.slice(p.length)) && c.length > p.length);
}

/** Pages qui ont une version anglaise (/en/…) : les pages publiques, plus les formulaires « Proposer » (sans version Markdown). */
export const aVersionAnglaise = (chemin: string): boolean =>
  estPagePublique(chemin) || /^\/proposer\/(evenement|tiers-a-tiers|ressource)\/?$/.test(chemin);

/** « /accompagner.md » → « /accompagner » ; « /index.md » → « / ». */
export function cheminDeMd(chemin: string): string | null {
  if (!chemin.endsWith(".md")) return null;
  const c = chemin.slice(0, -3);
  return c === "/index" || c === "" ? "/" : c;
}
export const mdDe = (chemin: string) => (chemin === "/" ? "/index.md" : `${chemin}.md`);

const td = new TurndownService({ headingStyle: "atx", bulletListMarker: "-", codeBlockStyle: "fenced", emDelimiter: "*" });
td.remove(["script", "style", "noscript", "svg", "iframe", "form", "button", "select", "input", "textarea", "img", "video", "canvas"] as (keyof HTMLElementTagNameMap)[]);
// Images : retirées (décoratives ; les visuels n'apportent rien à une IA sans leur description).
td.addRule("sans-images", { filter: ["img"], replacement: () => "" });
// Liens : adresses complètes, vers la version Markdown quand la page cible en a une.
const adresse = (href: string): string | null => {
  if (!href || href.startsWith("#") || /^javascript:/i.test(href)) return null;
  if (/^(mailto:|https?:)/i.test(href)) return href;
  const [chemin, reste = ""] = href.split(/(?=[?#])/);
  const cible = chemin.startsWith("/") && !reste && estPagePublique(chemin) ? mdDe(chemin.replace(/\/+$/, "") || "/") : href;
  return `${urlSite()}${cible.startsWith("/") ? "" : "/"}${cible}`;
};
td.addRule("liens", {
  filter: "a",
  replacement: (contenu, noeud) => {
    const el = noeud as HTMLElement;
    const url = adresse(el.getAttribute("href") ?? "");
    // Carte cliquable (titre, paragraphes) : on garde sa structure et on ajoute le lien en dessous.
    if (/<(h[1-6]|p|div|ul)\b/i.test(el.innerHTML ?? "")) {
      return `\n\n${contenu.trim()}${url ? `\n\n→ ${url}` : ""}\n\n`;
    }
    const texte = contenu.trim().replace(/\s+/g, " ");
    if (!texte) return "";
    return url ? `[${texte}](${url})` : texte;
  },
});

// Tableaux : en tableaux Markdown (cellules sur une ligne, liens gardés).
td.addRule("tableaux", {
  filter: "table",
  replacement: (_contenu, noeud) => {
    const tous = (el: Element, quoi: string[]): Element[] => {
      const res: Element[] = [];
      const parcourir = (n: Element) => { for (const e of Array.from(n.children)) { if (quoi.includes(e.tagName.toLowerCase())) res.push(e); parcourir(e); } };
      parcourir(el);
      return res;
    };
    const lignes = tous(noeud as HTMLElement, ["tr"]).map((tr) =>
      tous(tr, ["th", "td"]).map((c) => td.turndown((c as HTMLElement).innerHTML).replace(/\s*\n+\s*/g, " ").replace(/\|/g, "\\|").trim() || " "));
    if (lignes.length === 0) return "";
    const n = Math.max(...lignes.map((l) => l.length));
    const ligne = (l: string[]) => `| ${[...l, ...Array(n - l.length).fill(" ")].join(" | ")} |`;
    return `\n\n${ligne(lignes[0])}\n| ${Array(n).fill("---").join(" | ")} |\n${lignes.slice(1).map(ligne).join("\n")}\n\n`;
  },
});

const entites = (s: string) => s.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
  .replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");

/** Convertit une page HTML du site en Markdown (contenu de <main>, sans menus, formulaires ni images). */
export function pageEnMarkdown(html: string, chemin: string): { titre: string; description: string; markdown: string } {
  const titreBrut = entites(html.match(/<title>([\s\S]*?)<\/title>/i)?.[1] ?? "").replace(/^\[Bac à sable\]\s*/, "").replace(/\s*·\s*Trois-Tiers$/, "").trim();
  const titre = chemin === "/" ? "Trois-Tiers, réseau et communauté apprenante des lieux à haute valeur ajoutée territoriale" : titreBrut;
  const description = entites(html.match(/<meta name="description" content="([^"]*)"/i)?.[1] ?? "").trim();
  const main = html.match(/<main\b[^>]*>([\s\S]*)<\/main>/i)?.[1] ?? "";
  const nettoye = main
    .replace(/<nav\b[\s\S]*?<\/nav>/gi, "")
    // Morceaux posés côte à côte par la mise en page : on les sépare pour la lecture.
    .replace(/<\/span>\s*<span\b/gi, "</span> · <span").replace(/<\/b>\s*<span\b/gi, "</b> : <span")
    .replace(/<\/a>\s*<a\b/gi, "</a> · <a")
    .replace(/<form\b[\s\S]*?<\/form>/gi, "<p><em>(Formulaire à remplir en ligne, sur cette page.)</em></p>")
    .replace(/<details\b([^>]*)>/gi, "<div$1>").replace(/<\/details>/gi, "</div>")
    .replace(/<summary\b[^>]*>([\s\S]*?)<\/summary>/gi, "<div>$1</div>");
  let corps = td.turndown(nettoye).replace(/\n{3,}/g, "\n\n").trim();
  // Le titre de la page est déjà en tête : on retire le premier titre de niveau 1 s'il le répète.
  corps = corps.replace(/^#\s+(.+)\n+/, (ligne, t) => (t.trim() === titre ? "" : ligne));
  const url = `${urlSite()}${chemin}`;
  const entete = [`# ${titre || "Trois-Tiers"}`, description && `> ${description}`, `Source : ${url} · Trois-Tiers asbl · contenus sous licence CC BY-SA 4.0`]
    .filter(Boolean).join("\n\n");
  return { titre, description, markdown: `${entete}\n\n${corps}\n` };
}

/** Le sommaire llms.txt. `dynamiques` : fiches publiques (articles, nouvelles, projets, lieux, événements). */
export function sommaireLlms(dynamiques: { titre: string; chemin: string; description?: string; groupe: string }[]): string {
  const u = urlSite();
  const lignes = [
    "# Trois-Tiers",
    "",
    "> Trois-Tiers est une association belge (asbl) : réseau et communauté apprenante des lieux à haute valeur ajoutée territoriale. Elle accompagne la création et le développement de ces lieux, relie celles et ceux qui les font vivre, les aide à trouver des ressources (foncier, financement, compétences) et porte leur voix auprès des pouvoirs publics. Prestataire officiel de la Région wallonne pour l'accompagnement des tiers-lieux du Plan de relance.",
    "",
    "Chaque page du site existe en Markdown : ajouter « .md » à son adresse (« /index.md » pour l'accueil). Contenus sous licence CC BY-SA 4.0 : citez « Trois-Tiers » et la page source. Tout le contenu public en un fichier : " + `${u}/llms-full.txt`,
    "",
  ];
  const parRubrique = new Map<string, PagePublique[]>();
  for (const p of pagesFixes()) parRubrique.set(p.rubrique, [...(parRubrique.get(p.rubrique) ?? []), p]);
  for (const [r, pages] of parRubrique) {
    lignes.push(`## ${r}`, "");
    for (const p of pages) lignes.push(`- [${p.titre}](${u}${mdDe(p.chemin)})${p.description ? `: ${p.description}` : ""}`);
    lignes.push("");
  }
  const groupes = new Map<string, typeof dynamiques>();
  for (const d of dynamiques) groupes.set(d.groupe, [...(groupes.get(d.groupe) ?? []), d]);
  for (const [g, liste] of groupes) {
    lignes.push(`## ${g}`, "");
    for (const d of liste) lignes.push(`- [${d.titre}](${u}${mdDe(d.chemin)})${d.description ? `: ${d.description.replace(/\s+/g, " ").slice(0, 200)}` : ""}`);
    lignes.push("");
  }
  lignes.push("## Optional", "", `- [Plan du site](${u}/sitemap.xml)`, `- [Contact](${u}/contact.md): pour toute question, ou pour signaler une erreur dans ces pages`, "");
  return lignes.join("\n");
}

export function sitemap(chemins: string[]): string {
  const u = urlSite();
  const e = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
  return `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${
    [...new Set(chemins)].map((c) => `  <url><loc>${e(u + c)}</loc></url>`).join("\n")}\n</urlset>\n`;
}

export function robots(): string {
  const u = urlSite();
  if (!indexationOuverte()) return "# Site en préparation : pas encore d'indexation.\nUser-agent: *\nDisallow: /\n";
  return [
    "# Trois-Tiers : contenus publics sous licence CC BY-SA 4.0. Les IA sont bienvenues : voir /llms.txt.",
    "User-agent: *",
    "Allow: /",
    "Disallow: /membre", "Disallow: /admin", "Disallow: /connexion", "Disallow: /auth", "Disallow: /outils", "Disallow: /space2", "Disallow: /proposer",
    "",
    `Sitemap: ${u}/sitemap.xml`,
    `# Sommaire pour les IA : ${u}/llms.txt`,
    "",
  ].join("\n");
}
