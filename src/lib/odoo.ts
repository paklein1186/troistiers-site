/**
 * Événements et lettre d'information : restent sur Odoo pour l'instant (décision de PA du 1er décembre 2026 ; migration
 * vers ChangeTheGame plus tard). Le site relit les pages publiques des événements d'Odoo (balisage schema.org « Event ») :
 *   /event                 événements à venir (et en cours) ;
 *   /event?date=old        événements passés, page par page (/event/page/2?date=old…) ;
 *   /event/<slug>/register fiche d'un événement : dates de début et de fin, description, couverture, lieu.
 * L'inscription se fait toujours sur Odoo. Adresse d'Odoo : ODOO_URL, sinon data/contenu.yaml (liens.odoo).
 *
 * Ce qui vient d'Odoo est traité comme une donnée : textes décodés, description réduite à un HTML sûr (htmlSur),
 * adresses rendues absolues et limitées à http(s). Mémoire : 30 minutes pour les événements à venir, 6 heures pour les
 * passés ; si Odoo ne répond pas, la dernière copie reste servie (nouvel essai 5 minutes plus tard). Une page n'attend
 * jamais Odoo plus de quelques secondes : au-delà, elle s'affiche avec ce qu'elle a et la lecture se termine en fond.
 */
import { createRequire } from "node:module";
import { chargerContenu } from "./contenu";

// domino (analyseur HTML déjà utilisé par turndown) n'a pas de types de module : chargé par require.
const domino: { createDocument(html: string): any } = createRequire(import.meta.url)("@mixmark-io/domino"); // eslint-disable-line @typescript-eslint/no-explicit-any

export interface EvenementOdoo {
  /** Identifiant d'Odoo (« ag-extraordinaire-38 ») : sert aussi d'adresse sur le site (/agenda/<slug>). */
  slug: string;
  titre: string;
  /** Début, en UTC (ISO). */
  debut: string;
  /** Fin, en UTC (ISO), connue quand la fiche a été lue. */
  fin: string | null;
  /** Sous-titre de l'événement dans Odoo. */
  resume: string | null;
  /** « Dinant », « En ligne »… */
  ville: string | null;
  enLigne: boolean;
  /** Couverture (adresse absolue sur Odoo). */
  image: string | null;
  etiquettes: string[];
  /** Page de l'événement sur Odoo (inscription). */
  inscription: string;
}

export interface FicheOdoo {
  slug: string;
  titre: string;
  debut: string | null;
  fin: string | null;
  resume: string | null;
  /** Description réduite à un HTML sûr. */
  description: string;
  /** Description en texte simple (pour les résumés). */
  texte: string;
  image: string | null;
  /** Adresse complète du lieu (« Quatre Quarts, Rue Emile Henricot 61, Court-Saint-Etienne 1490 »). */
  adresse: string | null;
  enLigne: boolean;
  inscriptionsCloses: boolean;
  inscription: string;
}

const env = (k: string) => (import.meta.env?.[k] as string | undefined) || process.env[k] || undefined;
export const adresseOdoo = () => (env("ODOO_URL") ?? chargerContenu().liens.odoo ?? "").replace(/\/$/, "");
export const lienLettre = () => (adresseOdoo() ? `${adresseOdoo()}/newslettersub` : null);
export const lienEvenementsOdoo = () => (adresseOdoo() ? `${adresseOdoo()}/event` : null);

/** Une adresse web (lien de visioconférence…) plutôt qu'un lieu. */
export const estAdresseWeb = (s: string) => /(https?:\/\/|www\.|zoom\.us|meet\.google|teams\.microsoft)/i.test(s);
/** Liens de visioconférence : réservés aux inscrit·es, retirés de tout ce qui est repris d'Odoo. */
const VISIO = /https?:\/\/[^\s"'<>]*(zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|whereby\.com|meet\.jit\.si)[^\s"'<>]*/gi;

export const SLUG = /^[a-z0-9]+(?:-[a-z0-9]+)*-\d+$/;

const entites = (s: string) =>
  s.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n))).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");
const texte = (s: string | undefined) => (s ? entites(s.replace(/<[^>]+>/g, " ")).replace(/\s+/g, " ").trim() || null : null);

/** Date d'Odoo (« 2026-12-07 11:00:00Z », « 2026-12-07T11:00:00 », toujours en UTC) → ISO UTC. */
export function dateUtc(s: string | undefined | null): string | null {
  if (!s) return null;
  const t = s.trim().replace(" ", "T");
  const iso = /[zZ]|[+-]\d\d:?\d\d$/.test(t) ? t : `${t}Z`;
  return Number.isNaN(Date.parse(iso)) ? null : iso;
}

/** Adresse absolue, seulement http(s) (sinon null). */
export function absolue(href: string | null | undefined, base: string): string | null {
  if (!href) return null;
  try {
    const u = new URL(href.trim(), `${base}/`);
    return u.protocol === "https:" || u.protocol === "http:" ? u.href : null;
  } catch { return null; }
}

/** Image de couverture d'un bloc Odoo : style="background-image: url(…)" (guillemets en entités ou non). */
function couverture(bloc: string, base: string): string | null {
  const m = bloc.match(/o_record_cover_image[^>]*background-image:\s*url\(([^)]*)\)/i);
  if (!m) return null;
  const brut = entites(m[1]).trim().replace(/^["']|["']$/g, "");
  return absolue(brut, base);
}

/** Lit une page de liste d'événements d'Odoo (/event, /event?date=old…). Les dates d'Odoo sont en UTC. */
export function lireEvenementsOdoo(html: string, base: string): EvenementOdoo[] {
  const res: EvenementOdoo[] = [];
  const blocs = html.split(/<a\b[^>]*href="(\/event\/[a-z0-9-]+-\d+)\/register"[^>]*>/i);
  for (let i = 1; i + 1 < blocs.length; i += 2) {
    const slug = blocs[i].slice("/event/".length);
    const a = blocs[i + 1].split(/<\/article>/i)[0];
    if (!/schema\.org\/Event/.test(a) || !SLUG.test(slug)) continue;
    const debut = dateUtc(a.match(/itemprop="startDate"\s+content="([^"]+)"/)?.[1]);
    const titre = texte(a.match(/itemprop="name"[^>]*>([\s\S]*?)<\//)?.[1]);
    if (!debut || !titre) continue;
    // Odoo glisse le lien de visioconférence dans un bloc caché par sa feuille de style : jamais repris.
    const lieu = (a.match(/itemprop="location"[\s\S]*?<\/address>/i)?.[0] ?? a).replace(/<div class="css_non_editable_mode_hidden">[\s\S]*?<\/div>/gi, "");
    const localite = texte(lieu.match(/itemprop="addressLocality"[^>]*>([\s\S]*?)<\//)?.[1]);
    const enLigne = /<span[^>]*>\s*En ligne\s*<\/span>/i.test(lieu) || /OnlineEventAttendanceMode/.test(a) || /zoom\.us|meet\.google|teams\.microsoft/i.test(a);
    res.push({
      slug,
      titre,
      debut,
      fin: dateUtc(a.match(/itemprop="endDate"\s+content="([^"]+)"/)?.[1]),
      resume: texte(a.match(/itemprop="description"[^>]*>([\s\S]*?)<\//)?.[1]),
      ville: (localite && !estAdresseWeb(localite) ? localite : null) ?? (enLigne ? "En ligne" : null),
      enLigne,
      image: couverture(a, base),
      etiquettes: [...a.matchAll(/<span class="badge[^"]*"[^>]*>([\s\S]*?)<\/span>/gi)].map((m) => texte(m[1])).filter((t): t is string => !!t),
      inscription: `${base}/event/${slug}/register`,
    });
  }
  const vus = new Set<string>();
  return res.filter((e) => !vus.has(e.slug) && vus.add(e.slug)).sort((x, y) => x.debut.localeCompare(y.debut));
}

/** Numéro de la dernière page d'une liste d'Odoo (liens « /event/page/N »). */
export function dernierePage(html: string): number {
  const n = [...html.matchAll(/href="\/event\/page\/(\d+)/g)].map((m) => Number(m[1]));
  return Math.max(1, ...n);
}

// ---------------------------------------------------------------------------------------------------------------------
// HTML sûr : seul un petit sous-ensemble de balises passe, sans aucun attribut sauf href (http, https, mailto) et les
// images hébergées par Odoo lui-même. Tout le reste est retiré (scripts, styles, cadres, formulaires) ou déballé.

const GARDER = new Set(["p", "br", "strong", "b", "em", "i", "u", "ul", "ol", "li", "blockquote", "hr", "h3", "h4", "a", "img"]);
const TITRES: Record<string, string> = { h1: "h3", h2: "h3", h3: "h3", h4: "h4", h5: "h4", h6: "h4" };
const JETER = new Set(["script", "style", "iframe", "object", "embed", "form", "input", "button", "select", "textarea", "svg", "math",
  "noscript", "template", "video", "audio", "canvas", "link", "meta", "head", "title", "frame", "frameset", "base"]);
const echapper = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function htmlSur(html: string, base: string): string {
  const doc = domino.createDocument(`<!DOCTYPE html><html><body><div id="racine">${html}</div></body></html>`);
  const origine = (() => { try { return new URL(base).origin; } catch { return ""; } })();
  const rendre = (n: any): string => { // eslint-disable-line @typescript-eslint/no-explicit-any
    if (n.nodeType === 3) return echapper(String(n.data).replace(VISIO, "[lien de connexion envoyé aux inscrit·es]"));
    if (n.nodeType !== 1) return "";
    const nom = String(n.tagName).toLowerCase();
    if (JETER.has(nom)) return "";
    const enfants = Array.from(n.childNodes as ArrayLike<any>).map(rendre).join(""); // eslint-disable-line @typescript-eslint/no-explicit-any
    const balise = TITRES[nom] ?? nom;
    if (!GARDER.has(balise)) return /^(div|section|article|header|footer|aside|main|figure|figcaption|table|tr)$/.test(nom) ? ` ${enfants} ` : enfants;
    if (balise === "br" || balise === "hr") return `<${balise}>`;
    if (balise === "img") {
      const src = absolue(n.getAttribute("src"), base);
      if (!src || new URL(src).origin !== origine) return "";
      return `<img src="${echapper(src)}" alt="${echapper(n.getAttribute("alt") ?? "")}" loading="lazy" decoding="async">`;
    }
    if (balise === "a") {
      const h = (n.getAttribute("href") ?? "").trim();
      const href = /^mailto:/i.test(h) ? h : absolue(h, base);
      if (href && href.match(VISIO)) return enfants.replace(VISIO, "") || "[lien de connexion envoyé aux inscrit·es]";
      return href ? `<a href="${echapper(href)}" rel="noopener noreferrer">${enfants}</a>` : enfants;
    }
    return `<${balise}>${enfants}</${balise}>`;
  };
  const racine = doc.getElementById("racine");
  return (racine ? rendre(racine) : "")
    .replace(/<(p|h3|h4|li|blockquote|strong|em|b|i|u)>\s*<\/\1>/g, "").replace(/\s{2,}/g, " ").replace(/^<div>|<\/div>$/g, "").trim();
}

/** Lit la fiche d'un événement (/event/<slug>/register). */
export function lireFicheOdoo(html: string, base: string, slug: string): FicheOdoo | null {
  const evt = html.indexOf('itemtype="http://schema.org/Event"');
  if (evt < 0) return null;
  const corps = html.slice(evt);
  const meta = (p: string) => entites(html.match(new RegExp(`<meta (?:property|name)="${p}" content="([^"]*)"`))?.[1] ?? "").trim() || null;
  const titre = texte(corps.match(/<h1[^>]*itemprop="name"[^>]*>([\s\S]*?)<\/h1>/i)?.[1]) ?? meta("og:title");
  if (!titre) return null;
  // Description : le bloc itemprop="description" jusqu'à la barre latérale.
  const d = corps.match(/itemprop="description">([\s\S]*?)<\/div>\s*<\/div>\s*<\/div>\s*<aside/i)?.[1]
    ?? corps.match(/itemprop="description">([\s\S]*?)<aside/i)?.[1] ?? "";
  const description = htmlSur(d, base);
  // Lieu : Odoo ne l'affiche pas sur la fiche, mais le met dans le lien « Ajouter à Google Agenda ».
  const loc = html.match(/google\.com\/calendar\/render\?[^"]*?[?&;]location=([^"&]*)/)?.[1];
  let adresse: string | null = null;
  if (loc) { try { adresse = decodeURIComponent(loc.replace(/\+/g, " ")).replace(/\s+/g, " ").trim() || null; } catch { adresse = null; } }
  // Un lien (visioconférence) à la place d'une adresse : l'événement est en ligne, le lien n'est jamais repris.
  if (adresse && estAdresseWeb(adresse)) adresse = null;
  const enLigne = /OnlineEventAttendanceMode/.test(corps) || (!!loc && !adresse);
  return {
    slug,
    titre,
    debut: dateUtc(corps.match(/itemprop="startDate"\s+content="([^"]+)"/)?.[1]),
    fin: dateUtc(corps.match(/itemprop="endDate"\s+content="([^"]+)"/)?.[1]),
    resume: texte(corps.match(/<p class="lead"[^>]*>([\s\S]*?)<\/p>/i)?.[1]) ?? meta("og:description"),
    description,
    texte: texte(description.replace(/<\/?(strong|em|b|i|u|a)\b[^>]*>/g, "")) ?? "",
    image: couverture(corps, base) ?? absolue(meta("og:image"), base),
    adresse: enLigne && !adresse ? "En ligne" : adresse,
    enLigne,
    inscriptionsCloses: /inscriptions\s*<b>\s*sont cl[ôo]tur[ée]es/i.test(corps) || /Inscriptions termin[ée]es/i.test(corps),
    inscription: `${base}/event/${slug}/register`,
  };
}

// ---------------------------------------------------------------------------------------------------------------------
// Lecture et mémoire

export type Quand = "a-venir" | "passes";
const DUREE: Record<Quand, number> = { "a-venir": 30 * 60_000, passes: 6 * 3600_000 };
const NOUVEL_ESSAI = 5 * 60_000;
const DELAI_REQUETE = 6_000;
const ATTENTE_MAX = 4_000;
const PAGES_MAX = 12;

interface Copie<T> { quand: number; valeur: T; ok: boolean }
const listes = new Map<Quand, Copie<EvenementOdoo[]>>();
const enCours = new Map<string, Promise<unknown>>();
const fiches = new Map<string, Copie<FicheOdoo | null>>();

/** Vide la mémoire (tests). */
export function viderMemoireOdoo() { listes.clear(); enCours.clear(); fiches.clear(); }

async function lirePage(f: typeof fetch, url: string): Promise<string> {
  const r = await f(url, { signal: AbortSignal.timeout(DELAI_REQUETE), headers: { accept: "text/html" }, redirect: "follow" });
  if (!r.ok) throw new Error(`HTTP ${r.status} ${url}`);
  return r.text();
}

async function chargerListe(f: typeof fetch, base: string, quand: Quand): Promise<EvenementOdoo[]> {
  const q = quand === "passes" ? "?date=old" : "";
  const premiere = await lirePage(f, `${base}/event${q}`);
  const n = Math.min(dernierePage(premiere), PAGES_MAX);
  const suite = await Promise.all(Array.from({ length: n - 1 }, (_, i) => lirePage(f, `${base}/event/page/${i + 2}${q}`)));
  const vus = new Set<string>();
  return [premiere, ...suite].flatMap((h) => lireEvenementsOdoo(h, base)).filter((e) => !vus.has(e.slug) && vus.add(e.slug));
}

/** Attend une promesse au plus `ms` millisecondes ; au-delà, renvoie `defaut` (la promesse continue en fond). */
function auPlus<T>(p: Promise<T>, ms: number, defaut: T): Promise<T> {
  return new Promise((ok) => {
    const t = setTimeout(() => ok(defaut), ms);
    p.then((v) => { clearTimeout(t); ok(v); }, () => { clearTimeout(t); ok(defaut); });
  });
}

/** Une seule lecture à la fois par clé. */
function unique<T>(cle: string, faire: () => Promise<T>): Promise<T> {
  const deja = enCours.get(cle) as Promise<T> | undefined;
  if (deja) return deja;
  const p = faire().finally(() => enCours.delete(cle));
  enCours.set(cle, p);
  return p;
}

/** Fin d'un événement (ou début + 6 heures si la fin n'est pas connue). */
export const finOuDebut = (e: { debut: string; fin: string | null }) => (e.fin ? Date.parse(e.fin) : Date.parse(e.debut) + 6 * 3600_000);

function completer(e: EvenementOdoo): EvenementOdoo {
  const fiche = fiches.get(e.slug)?.valeur;
  if (!fiche) return e;
  return { ...e, fin: e.fin ?? fiche.fin, resume: e.resume ?? fiche.resume ?? (fiche.texte ? court(fiche.texte, 180) : null), image: e.image ?? fiche.image,
    ville: e.ville ?? (fiche.adresse ? villeDe(fiche.adresse) : null) };
}

export const court = (s: string, n: number) => (s.length <= n ? s : `${s.slice(0, n).replace(/\s+\S*$/, "")}…`);
/** « Quatre Quarts, Rue Emile Henricot 61, Court-Saint-Etienne 1490 » → « Court-Saint-Etienne ». */
export function villeDe(adresse: string): string {
  const morceaux = adresse.split(",").map((s) => s.trim()).filter((s) => s && !/^(belgique|belgium|france)$/i.test(s));
  const dernier = morceaux.at(-1) ?? adresse;
  return dernier.replace(/\b\d{4,5}\b/g, "").replace(/\s+/g, " ").trim() || dernier;
}

export interface ResultatListe { evenements: EvenementOdoo[]; /** Odoo n'a pas répondu et aucune copie n'existe. */ indisponible: boolean; /** Copie servie alors qu'Odoo ne répond pas. */ ancienne: boolean }

/** Événements à venir (du plus proche au plus lointain) ou passés (du plus récent au plus ancien). */
export async function listeOdoo(quand: Quand, opts: { f?: typeof fetch; maintenant?: number; attente?: number } = {}): Promise<ResultatListe> {
  const f = opts.f ?? fetch;
  const maintenant = opts.maintenant ?? Date.now();
  const base = adresseOdoo();
  if (!base) return { evenements: [], indisponible: true, ancienne: false };
  const copie = listes.get(quand);
  const fraiche = copie && maintenant - copie.quand < (copie.ok ? DUREE[quand] : NOUVEL_ESSAI);
  if (!fraiche) {
    const lecture = unique(`liste:${quand}`, async () => {
      try {
        const l = await chargerListe(f, base, quand);
        listes.set(quand, { quand: Date.now(), valeur: l, ok: true });
      } catch (e) {
        console.error(`Événements Odoo (${quand}) :`, e);
        const avant = listes.get(quand);
        listes.set(quand, { quand: Date.now(), valeur: avant?.valeur ?? [], ok: false });
      }
    });
    // Une copie existe : on la sert tout de suite, la nouvelle lecture se fait en fond. Sinon, on attend un peu.
    await (copie ? Promise.resolve() : auPlus(lecture, opts.attente ?? ATTENTE_MAX, undefined));
  }
  const c = listes.get(quand);
  if (!c) return { evenements: [], indisponible: true, ancienne: false };
  const tous = c.valeur.map(completer);
  const evenements = quand === "a-venir"
    ? tous.filter((e) => finOuDebut(e) > maintenant).sort((x, y) => x.debut.localeCompare(y.debut))
    : tous.filter((e) => Date.parse(e.debut) < maintenant).sort((x, y) => y.debut.localeCompare(x.debut));
  return { evenements, indisponible: !c.ok && c.valeur.length === 0, ancienne: !c.ok && c.valeur.length > 0 };
}

/** Compatibilité : les événements à venir seuls. */
export async function evenementsOdoo(f: typeof fetch = fetch, maintenant = Date.now()): Promise<EvenementOdoo[]> {
  return (await listeOdoo("a-venir", { f, maintenant })).evenements;
}

/** Fiche d'un événement (gardée 30 minutes s'il est à venir, 6 heures s'il est passé). null : introuvable. */
export async function ficheOdoo(slug: string, opts: { f?: typeof fetch; maintenant?: number; attente?: number } = {}): Promise<FicheOdoo | null> {
  const f = opts.f ?? fetch;
  const maintenant = opts.maintenant ?? Date.now();
  const base = adresseOdoo();
  if (!base || !SLUG.test(slug)) return null;
  const copie = fiches.get(slug);
  const duree = copie?.valeur?.debut && finOuDebut({ debut: copie.valeur.debut, fin: copie.valeur.fin }) < maintenant ? DUREE.passes : DUREE["a-venir"];
  if (copie && maintenant - copie.quand < (copie.ok ? duree : NOUVEL_ESSAI)) return copie.valeur;
  const lecture = unique(`fiche:${slug}`, async () => {
    try {
      const fiche = lireFicheOdoo(await lirePage(f, `${base}/event/${slug}/register`), base, slug);
      fiches.set(slug, { quand: Date.now(), valeur: fiche, ok: true });
    } catch (e) {
      console.error(`Fiche Odoo ${slug} :`, e);
      fiches.set(slug, { quand: Date.now(), valeur: fiches.get(slug)?.valeur ?? null, ok: false });
    }
  });
  await (copie ? Promise.resolve() : auPlus(lecture, opts.attente ?? ATTENTE_MAX, undefined));
  return fiches.get(slug)?.valeur ?? null;
}

/**
 * Lit en fond les fiches qui manquent (heures de fin, lieux), trois à la fois, et attend au plus `attente` ms.
 * Les listes affichées ensuite sont complétées avec ce qui est arrivé.
 */
export async function lireFiches(evenements: EvenementOdoo[], attente: number, f: typeof fetch = fetch): Promise<void> {
  const manquantes = evenements.filter((e) => !fiches.has(e.slug)).map((e) => e.slug);
  if (manquantes.length === 0) return;
  const file = [...manquantes];
  const ouvrier = async () => { for (let s = file.shift(); s; s = file.shift()) await ficheOdoo(s, { f, attente: DELAI_REQUETE + 500 }); };
  const tout = Promise.all([ouvrier(), ouvrier(), ouvrier()]).then(() => undefined);
  await auPlus(tout, attente, undefined);
}

// ---------------------------------------------------------------------------------------------------------------------
// Dates lisibles (heure de Bruxelles)

const TZ = "Europe/Brussels";
const FORMAT = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, weekday: "long", day: "numeric", month: "long", year: "numeric" });
const HEURE = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, hour: "numeric", minute: "2-digit" });
const JOUR = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, day: "numeric" });
const MOIS = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, month: "short" });
const JOUR_MOIS = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, day: "numeric", month: "long" });
const ANNEE = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, year: "numeric" });
const CLE_JOUR = new Intl.DateTimeFormat("fr-CA", { timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit" });

const heure = (iso: string) => HEURE.format(new Date(iso)).replace(":", " h ").replace(/ h 00$/, " h");
export const dateLisible = (iso: string) => `${FORMAT.format(new Date(iso))} · ${heure(iso)}`;
export const anneeDe = (iso: string) => ANNEE.format(new Date(iso));
const DATE_COURTE = new Intl.DateTimeFormat("fr-BE", { timeZone: TZ, day: "numeric", month: "long", year: "numeric" });
/** « 17 septembre 2026 » */
export const dateCourte = (iso: string) => DATE_COURTE.format(new Date(iso));

/** Bloc de date d'une carte : jour, mois abrégé, et jour de fin si l'événement dure plusieurs jours. */
export function blocDate(debut: string, fin: string | null): { jour: string; mois: string; jourFin: string | null; moisFin: string | null } {
  const d = new Date(debut);
  const plusieurs = fin && CLE_JOUR.format(new Date(fin)) !== CLE_JOUR.format(d);
  return {
    jour: JOUR.format(d), mois: MOIS.format(d).replace(/\.$/, ""),
    jourFin: plusieurs ? JOUR.format(new Date(fin!)) : null,
    moisFin: plusieurs && MOIS.format(new Date(fin!)) !== MOIS.format(d) ? MOIS.format(new Date(fin!)).replace(/\.$/, "") : null,
  };
}

/** « mardi 7 décembre 2026 · 12 h → 14 h », « du 3 au 5 juin 2027 », … */
export function periodeLisible(debut: string, fin: string | null): string {
  if (!fin || Date.parse(fin) <= Date.parse(debut)) return dateLisible(debut);
  const d = new Date(debut), f = new Date(fin);
  if (CLE_JOUR.format(d) === CLE_JOUR.format(f)) return `${FORMAT.format(d)} · ${heure(debut)} → ${heure(fin)}`;
  const memeAnnee = ANNEE.format(d) === ANNEE.format(f);
  return `du ${JOUR_MOIS.format(d)}${memeAnnee ? "" : ` ${ANNEE.format(d)}`} (${heure(debut)}) au ${JOUR_MOIS.format(f)} ${ANNEE.format(f)} (${heure(fin)})`;
}

/** Heures seules, pour les cartes : « 12 h → 14 h » (même jour) ; null si plusieurs jours. */
export function heuresLisibles(debut: string, fin: string | null): string {
  if (!fin || Date.parse(fin) <= Date.parse(debut)) return heure(debut);
  return CLE_JOUR.format(new Date(debut)) === CLE_JOUR.format(new Date(fin)) ? `${heure(debut)} → ${heure(fin)}` : `${heure(debut)} → ${JOUR_MOIS.format(new Date(fin))} ${heure(fin)}`;
}

/** Lien de recherche OpenStreetMap pour une adresse. */
export const lienCarte = (adresse: string) => `https://www.openstreetmap.org/search?query=${encodeURIComponent(adresse)}`;
