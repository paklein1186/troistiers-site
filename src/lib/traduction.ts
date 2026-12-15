import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { createRequire } from "node:module";
import { parse } from "yaml";

/**
 * Version anglaise des pages publiques (décision de PA du 2/12/2026 : pages publiques, fichiers de traduction relus).
 *
 * Une seule source : la page française. Pour /en/<page>, le serveur rend la page française puis remplace chaque bloc
 * de texte par sa traduction lue dans i18n/en.yaml (clé = texte français). Un bloc sans traduction reste en français :
 * rien ne casse, et `npm run i18n:manquants` liste ce qui manque.
 *
 * Bloc de texte = élément qui porte lui-même du texte et dont les enfants ne sont que des éléments « en ligne »
 * (liens, gras, italique…). Ces enfants deviennent des repères numérotés : « Voir <1>la carte</1> des lieux. » ;
 * la traduction garde les mêmes repères (« See the <1>map</1> of places. »), qui reprennent les balises d'origine
 * avec leurs attributs (liens, classes). Attributs traduits : alt, title, placeholder, aria-label, data-libelle (titres de colonnes sur téléphone), content des
 * balises meta de description.
 */

// domino (analyseur HTML déjà utilisé par turndown) n'a pas de types de module : chargé par require.
const domino: { createDocument(html: string): any } = createRequire(import.meta.url)("@mixmark-io/domino"); // eslint-disable-line @typescript-eslint/no-explicit-any

export type Dictionnaire = Record<string, string>;

const EN_LIGNE = new Set(["a", "abbr", "b", "bdi", "br", "cite", "code", "em", "i", "kbd", "mark", "q", "s", "small", "span", "strong", "sub", "sup", "time", "u", "wbr", "img", "data"]);
const VIDES = new Set(["br", "img", "wbr", "input"]);
const IGNORES = new Set(["script", "style", "svg", "noscript", "template", "pre", "textarea", "code"]);
const ATTRIBUTS = ["alt", "title", "placeholder", "aria-label", "data-libelle"];

const espaces = (s: string) => s.replace(/\s+/g, " ").trim();
const echapper = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/* eslint-disable @typescript-eslint/no-explicit-any */
type Noeud = any;

function ignore(el: Noeud): boolean {
  const tag = el.nodeName.toLowerCase();
  return IGNORES.has(tag) || el.hasAttribute?.("data-no-translate") || el.getAttribute?.("translate") === "no";
}

const texteDirect = (el: Noeud) => Array.from(el.childNodes as Noeud[]).some((n) => n.nodeType === 3 && n.data.trim());
const enfantsEnLigne = (el: Noeud) => Array.from(el.children as Noeud[]).every((c) => EN_LIGNE.has(c.nodeName.toLowerCase()) && !ignore(c) && Array.from(c.children as Noeud[]).every((p) => EN_LIGNE.has(p.nodeName.toLowerCase())));

/** Le gabarit d'un bloc : texte avec repères <n>…</n> et <n/>, plus les balises d'origine pour la reconstruction. */
function gabarit(el: Noeud): { cle: string; balises: Noeud[] } {
  const balises: Noeud[] = [];
  const parcourir = (n: Noeud): string => {
    let s = "";
    for (const c of Array.from(n.childNodes as Noeud[])) {
      if (c.nodeType === 3) s += c.data;
      else if (c.nodeType === 1) {
        balises.push(c);
        const k = balises.length;
        s += VIDES.has(c.nodeName.toLowerCase()) ? `<${k}/>` : `<${k}>${parcourir(c)}</${k}>`;
      }
    }
    return s;
  };
  return { cle: espaces(parcourir(el)), balises };
}

/** Ouverture d'une balise d'origine (avec ses attributs), pour reconstruire le bloc traduit. */
function ouverture(el: Noeud): string {
  const tag = el.nodeName.toLowerCase();
  const attrs = Array.from(el.attributes as Noeud[]).map((a) => ` ${a.name}="${String(a.value).replace(/&/g, "&amp;").replace(/"/g, "&quot;")}"`).join("");
  return `<${tag}${attrs}>`;
}

/** Reconstruit le HTML d'un bloc à partir de sa traduction. Renvoie null si les repères ne correspondent pas. */
export function reconstruire(traduction: string, balises: Noeud[], lienLangue: (href: string) => string = (h) => h): string | null {
  let ok = true;
  const html = echapper(traduction)
    .replace(/&lt;(\d+)\/&gt;/g, (_, k) => { const b = balises[Number(k) - 1]; if (!b) { ok = false; return ""; } return ouvrirAvecLien(b, lienLangue).replace(/>$/, VIDES.has(b.nodeName.toLowerCase()) ? ">" : `></${b.nodeName.toLowerCase()}>`); })
    .replace(/&lt;(\d+)&gt;/g, (_, k) => { const b = balises[Number(k) - 1]; if (!b) { ok = false; return ""; } return ouvrirAvecLien(b, lienLangue); })
    .replace(/&lt;\/(\d+)&gt;/g, (_, k) => { const b = balises[Number(k) - 1]; if (!b) { ok = false; return ""; } return `</${b.nodeName.toLowerCase()}>`; });
  return ok ? html : null;
}

function ouvrirAvecLien(b: Noeud, lienLangue: (href: string) => string): string {
  if (b.nodeName.toLowerCase() === "a" && b.getAttribute("href")) b.setAttribute("href", lienLangue(b.getAttribute("href")));
  return ouverture(b);
}

/** Parcourt les blocs de texte d'un document ; `rappel` reçoit chaque bloc (élément + gabarit). */
function parcourirBlocs(racine: Noeud, rappel: (el: Noeud, g: { cle: string; balises: Noeud[] }) => void, rappelTexte: (n: Noeud) => void) {
  const visiter = (el: Noeud) => {
    if (ignore(el)) return;
    if (texteDirect(el) && enfantsEnLigne(el)) { rappel(el, gabarit(el)); return; }
    for (const c of Array.from(el.childNodes as Noeud[])) {
      if (c.nodeType === 3 && c.data.trim()) rappelTexte(c);
      else if (c.nodeType === 1) visiter(c);
    }
  };
  visiter(racine);
}

function attributsATraduire(doc: Noeud): { el: Noeud; nom: string }[] {
  const res: { el: Noeud; nom: string }[] = [];
  for (const nom of ATTRIBUTS) for (const el of Array.from(doc.querySelectorAll(`[${nom}]`) as Noeud[])) if (!el.closest("[data-no-translate]") && espaces(el.getAttribute(nom))) res.push({ el, nom });
  for (const el of Array.from(doc.querySelectorAll('meta[name="description"], meta[property="og:title"], meta[property="og:description"]') as Noeud[])) res.push({ el, nom: "content" });
  return res;
}

/** Les textes français d'une page (clés du dictionnaire), dans l'ordre, sans doublon. */
export function extraireTextes(html: string): string[] {
  const doc = domino.createDocument(html);
  const vus = new Set<string>();
  const garder = (s: string) => { if (s && /\p{L}/u.test(s)) vus.add(s); };
  parcourirBlocs(doc.documentElement, (_el, g) => garder(g.cle), (n) => garder(espaces(n.data)));
  for (const { el, nom } of attributsATraduire(doc)) garder(espaces(el.getAttribute(nom)));
  return [...vus];
}

// Nombres qui changent (« 51 membres », « 142 articles ») : une entrée du dictionnaire peut écrire {n} à leur place.
// Les repères <1>, </1>, <2/> ne sont jamais pris pour des nombres.
const NOMBRES = /(<\/?\d+\/?>)|(\d+(?:[.,\u00a0\u202f]\d+)*)/g;

/** La traduction d'un texte : entrée exacte, sinon entrée avec {n} à la place des nombres (repris dans l'ordre). */
export function chercher(dico: Dictionnaire, cle: string): string | undefined {
  if (dico[cle]) return dico[cle];
  const nombres: string[] = [];
  const modele = cle.replace(NOMBRES, (m, repere) => { if (repere) return m; nombres.push(m); return "{n}"; });
  const t = nombres.length ? dico[modele] : undefined;
  if (!t) return undefined;
  let i = 0;
  return t.replace(/\{n\}/g, () => nombres[i++] ?? "");
}

/** Traduit une page HTML rendue. `lienLangue` réécrit les liens internes vers la version anglaise. */
export function traduireHtml(html: string, dico: Dictionnaire, lienLangue: (href: string) => string): string {
  const doc = domino.createDocument(html);
  parcourirBlocs(doc.documentElement, (el, g) => {
    const t = chercher(dico, g.cle);
    const rendu = t ? reconstruire(t, g.balises, lienLangue) : null;
    if (rendu !== null) el.innerHTML = rendu;
    else for (const b of g.balises) if (b.nodeName.toLowerCase() === "a" && b.getAttribute("href")) b.setAttribute("href", lienLangue(b.getAttribute("href")));
  }, (n) => { const t = chercher(dico, espaces(n.data)); if (t) n.data = ` ${t} `; });
  for (const { el, nom } of attributsATraduire(doc)) { const t = chercher(dico, espaces(el.getAttribute(nom))); if (t) el.setAttribute(nom, t); }
  for (const a of Array.from(doc.querySelectorAll("a[href]:not([hreflang])") as Noeud[])) a.setAttribute("href", lienLangue(a.getAttribute("href")));
  doc.documentElement.setAttribute("lang", "en");
  const doctype = /^\s*<!doctype[^>]*>/i.exec(html)?.[0] ?? "<!DOCTYPE html>";
  return `${doctype}\n${doc.documentElement.outerHTML}`;
}

let cache: { quand: number; dico: Dictionnaire } | null = null;

/** Le dictionnaire anglais (i18n/en.yaml), relu au plus une fois par minute pour suivre les corrections. */
export function dictionnaireAnglais(chemin = resolve(process.cwd(), "i18n/en.yaml"), maintenant = Date.now()): Dictionnaire {
  if (cache && maintenant - cache.quand < 60_000) return cache.dico;
  const brut = existsSync(chemin) ? (parse(readFileSync(chemin, "utf8")) ?? {}) : {};
  const dico: Dictionnaire = {};
  for (const [fr, en] of Object.entries(brut as Record<string, unknown>)) if (typeof en === "string" && en.trim()) dico[espaces(fr)] = en.trim();
  cache = { quand: maintenant, dico };
  return dico;
}

/** Lien interne vers une page publique → sa version anglaise (/en/…) ; les autres liens ne changent pas. */
export function lienVersAnglais(href: string, estPublique: (chemin: string) => boolean): string {
  if (!href.startsWith("/") || href.startsWith("//") || href.startsWith("/en/") || href === "/en") return href;
  const m = /^([^?#]*)(.*)$/.exec(href)!;
  const chemin = m[1].length > 1 ? m[1].replace(/\/+$/, "") : m[1];
  // Un fichier (document, image : « /savoirs/233/fiche.pdf ») n'a pas de version anglaise.
  if (/\.[a-z0-9]{2,5}$/i.test(chemin) || !estPublique(chemin)) return href;
  return `${chemin === "/" ? "/en" : `/en${chemin}`}${m[2]}`;
}
