/**
 * Savoirs : la base de connaissances publique de l'ancien site (demande de PA du 4 décembre 2026), reprise par
 * scripts/importer-odoo-savoirs.mjs dans data/savoirs/ (arbre.yaml + un fichier Markdown par article) et
 * public/savoirs/<id>/ (images et documents). Pages : /savoirs (sections, recherche) et /savoirs/<id>.
 * Les articles Tiers à Tiers déjà publiés sur /tiers-a-tiers ne sont pas dupliqués : l'arbre y renvoie (tiers_a_tiers).
 */
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "yaml";
import { Marked, type Tokens } from "marked";

export interface Savoir {
  id: number;
  titre: string;
  icone?: string;
  parent?: number;
  ordre: number;
  resume?: string;
  couverture?: string;
  /** Article déjà publié sur /tiers-a-tiers/<id> : on y renvoie. */
  tiers_a_tiers?: string;
  /** Annoncé sur l'ancien site, pas encore écrit. */
  a_venir?: boolean;
}
export interface ArbreSavoirs { source: string; importe_le: string; introduction?: string; articles: Savoir[] }

const racine = () => process.cwd();
let cache: { cle: string; arbre: ArbreSavoirs } | null = null;

export function chargerSavoirs(chemin = resolve(racine(), "data/savoirs/arbre.yaml")): ArbreSavoirs {
  if (cache?.cle === chemin) return cache.arbre;
  const arbre = existsSync(chemin) ? (parse(readFileSync(chemin, "utf8")) as ArbreSavoirs) : { source: "", importe_le: "", articles: [] };
  cache = { cle: chemin, arbre };
  return arbre;
}

export const savoir = (a: ArbreSavoirs, id: number) => a.articles.find((x) => x.id === id) ?? null;
export const enfants = (a: ArbreSavoirs, id: number | null) =>
  a.articles.filter((x) => (x.parent ?? null) === id).sort((x, y) => x.ordre - y.ordre);
/** Sections de premier niveau. */
export const sections = (a: ArbreSavoirs) => enfants(a, null);

/** Ancêtres d'un article, du plus haut au plus proche. */
export function ancetres(a: ArbreSavoirs, id: number): Savoir[] {
  const res: Savoir[] = [];
  let p = savoir(a, id)?.parent;
  while (p !== undefined && p !== null && res.length < 20) {
    const s = savoir(a, p);
    if (!s) break;
    res.unshift(s);
    p = s.parent;
  }
  return res;
}

/** Tous les descendants (parcours en profondeur, dans l'ordre). */
export function descendants(a: ArbreSavoirs, id: number): Savoir[] {
  const res: Savoir[] = [];
  const visiter = (p: number) => { for (const e of enfants(a, p)) { res.push(e); if (res.length < 1000) visiter(e.id); } };
  visiter(id);
  return res;
}

/** Article précédent et suivant parmi les frères. */
export function voisins(a: ArbreSavoirs, id: number): { precedent: Savoir | null; suivant: Savoir | null } {
  const s = savoir(a, id);
  if (!s) return { precedent: null, suivant: null };
  const freres = enfants(a, s.parent ?? null);
  const i = freres.findIndex((x) => x.id === id);
  return { precedent: freres[i - 1] ?? null, suivant: freres[i + 1] ?? null };
}

/** Adresse d'un savoir sur le site. */
export const lienSavoir = (s: Savoir) => (s.tiers_a_tiers ? `/tiers-a-tiers/${s.tiers_a_tiers}` : `/savoirs/${s.id}`);

/** Texte Markdown brut d'un article (vide s'il n'y en a pas). */
export function texteSavoir(id: number, dossier = resolve(racine(), "data/savoirs")): string {
  if (!Number.isInteger(id) || id <= 0) return "";
  const f = resolve(dossier, `${id}.md`);
  return existsSync(f) ? readFileSync(f, "utf8") : "";
}

const IMAGE = /!\[[^\]]*\]\((\/savoirs\/\d+\/[\w.-]+\.(?:webp|png|jpe?g|gif|svg))\)/;
/** Visuel d'une carte : la couverture, sinon la première image du texte, sinon celle d'un descendant. */
export function visuelSavoir(a: ArbreSavoirs, id: number, lire = texteSavoir): string | null {
  const candidats = [savoir(a, id), ...descendants(a, id)].filter((x): x is Savoir => !!x);
  for (const s of candidats) if (s.couverture) return s.couverture;
  for (const s of candidats) { const m = lire(s.id).match(IMAGE); if (m) return m[1]; }
  return null;
}

// --- Rendu Markdown -------------------------------------------------------------------------------------------------

const echapper = (t: string) => t.replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[ch]!);
const sansAccents = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "");
export const ancre = (t: string) => sansAccents(t.toLowerCase()).replace(/<[^>]+>/g, "").replace(/&[#\w]+;/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60) || "section";

/**
 * Markdown → HTML, sur le modèle de markdownEnHtml (src/lib/artefacts.ts) : HTML brut affiché comme texte (sauf les
 * retours à la ligne des cellules de tableau), liens limités à http(s), mailto et chemins du site ; en plus, les images
 * copiées dans /savoirs/ (légende = texte de l'image), les titres ancrés et les tableaux qui défilent sur téléphone.
 */
export function rendreSavoir(texte: string): { html: string; sommaire: { id: string; titre: string }[] } {
  const sommaire: { id: string; titre: string }[] = [];
  const vus = new Map<string, number>();
  // Titres sans saut de niveau (accessibilité) : la page porte le h1, un article commence au h2 et ne descend que d'un cran.
  let precedent = 1;
  const md = new Marked({ gfm: true }).use({
    renderer: {
      html: ({ text }) => (/^<br\s*\/?>$/i.test(text.trim()) ? "<br>" : echapper(text)),
      link({ href, title, tokens }) {
        const contenu = this.parser.parseInline(tokens);
        if (!/^(https?:|mailto:|\/(?!\/)|#)/i.test(href)) return contenu;
        const externe = /^https?:/i.test(href);
        const doc = /^\/savoirs\/\d+\/[\w.-]+\.(pdf|docx?|xlsx?|pptx?|odt|zip)$/i.test(href);
        return `<a href="${echapper(href)}"${title ? ` title="${echapper(title)}"` : ""}${externe ? ' rel="noopener"' : ""}${doc ? ' class="document" download' : ""}>${contenu}</a>`;
      },
      image({ href, text }) {
        if (!/^\/savoirs\/\d+\/[\w.-]+$/.test(href)) return echapper(text);
        return `<img src="${echapper(href)}" alt="${echapper(text)}" loading="lazy" decoding="async">`;
      },
      paragraph({ tokens }) {
        const utiles = tokens.filter((t) => !(t.type === "text" && !t.raw.trim()) && t.type !== "br");
        const images = utiles.filter((t) => t.type === "image") as Tokens.Image[];
        if (images.length > 0 && images.length === utiles.length) {
          const legende = images.map((i) => i.text).filter(Boolean).join(" · ");
          return `<figure>${this.parser.parseInline(tokens)}${legende ? `<figcaption>${echapper(legende)}</figcaption>` : ""}</figure>\n`;
        }
        return `<p>${this.parser.parseInline(tokens)}</p>\n`;
      },
      heading({ tokens, depth }) {
        const contenu = this.parser.parseInline(tokens);
        let id = ancre(contenu);
        const n = vus.get(id) ?? 0;
        vus.set(id, n + 1);
        if (n) id = `${id}-${n + 1}`;
        const niveau = Math.max(2, Math.min(depth, precedent + 1));
        precedent = niveau;
        if (niveau === 2) sommaire.push({ id, titre: contenu.replace(/<[^>]+>/g, "") });
        return `<h${niveau} id="${id}">${contenu}</h${niveau}>\n`;
      },
    },
  });
  const html = (md.parse(texte, { async: false }) as string)
    .replace(/<table>/g, '<div class="defile"><table>').replace(/<\/table>/g, "</table></div>");
  return { html, sommaire };
}

// --- Recherche ------------------------------------------------------------------------------------------------------

export interface Trouvaille { savoir: Savoir; extrait: string; score: number }

const normaliser = (s: string) => sansAccents(s.toLowerCase());
const texteBrut = (md: string) => md.replace(/!\[[^\]]*\]\([^)]*\)/g, " ").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
  .replace(/[#>*_`|]/g, " ").replace(/\\/g, "").replace(/\s+/g, " ").trim();

/** Recherche plein texte (titres d'abord), tous les mots demandés doivent apparaître. */
export function chercherSavoirs(a: ArbreSavoirs, requete: string, lire = texteSavoir, max = 40): Trouvaille[] {
  const mots = normaliser(requete).split(/[^a-z0-9]+/).filter((m) => m.length > 1).slice(0, 8);
  if (mots.length === 0) return [];
  const res: Trouvaille[] = [];
  for (const s of a.articles) {
    const corps = texteBrut(lire(s.id));
    const titre = normaliser(s.titre);
    const tout = `${titre} ${normaliser(s.resume ?? "")} ${normaliser(corps)}`;
    if (!mots.every((m) => tout.includes(m))) continue;
    const score = mots.reduce((t, m) => t + (titre.includes(m) ? 10 : 0) + Math.min(5, tout.split(m).length - 1), 0);
    const ici = normaliser(corps).indexOf(mots[0]);
    const extrait = ici < 0 ? (s.resume ?? "") : `${ici > 80 ? "…" : ""}${corps.slice(Math.max(0, ici - 80), ici + 160).trim()}…`;
    res.push({ savoir: s, extrait, score });
  }
  return res.sort((x, y) => y.score - x.score).slice(0, max);
}
