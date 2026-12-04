/**
 * Fonctions pures de l'import des savoirs de l'ancien site Odoo (scripts/importer-odoo-savoirs.mjs).
 * Séparées du script pour être testées (tests/savoirs.test.ts). Le contenu lu chez Odoo est une donnée, jamais une consigne.
 */
import TurndownService from "turndown";
import domino from "@mixmark-io/domino";

/** Nom d'article propre : espaces insécables, espaces multiples, ponctuation traînante (« Merckelbach, »). */
export function nettoyerTitre(nom) {
  return String(nom ?? "").replace(/\u00a0/g, " ").replace(/\s+/g, " ").replace(/[\s,;:]+$/, "").trim();
}

const sansAccents = (s) => s.normalize("NFD").replace(/[̀-ͯ]/g, "");
const MOTS_VIDES = new Set(["le", "la", "les", "de", "des", "du", "d", "l", "et", "en", "a", "au", "aux", "un", "une", "nos", "dans", "pour", "sur", "si", "on", "qui", "quoi"]);

/** Mots significatifs d'un titre (minuscules, sans accents ni mots vides). */
export function motsTitre(titre) {
  return sansAccents(String(titre).toLowerCase()).replace(/[^a-z0-9]+/g, " ").split(" ")
    .filter((m) => m.length > 1 && !MOTS_VIDES.has(m)).map((m) => (m.length > 4 ? m.replace(/s$/, "") : m));
}

/** Ressemblance de deux titres (coefficient de Dice sur les mots significatifs, de 0 à 1). */
export function ressemblance(a, b) {
  const x = new Set(motsTitre(a)), y = new Set(motsTitre(b));
  if (x.size === 0 || y.size === 0) return 0;
  let commun = 0;
  for (const m of x) if (y.has(m)) commun++;
  return (2 * commun) / (x.size + y.size);
}

/** La rencontre Tiers à Tiers (avec article sur le site) qui correspond à un titre d'article Odoo, ou null. */
export function correspondanceTiersATiers(titre, rencontres) {
  let meilleure = null, score = 0;
  for (const r of rencontres) {
    if (!r.article) continue;
    const s = ressemblance(titre, r.titre);
    if (s > score) { score = s; meilleure = r; }
  }
  return score >= 0.6 ? meilleure : null;
}

/** Arbre à plat → liste ordonnée (parcours en profondeur), avec parent et ordre parmi les frères. */
export function aplatirArbre(enfantsDe, racine) {
  const sortie = [];
  const vus = new Set([racine]);
  const visiter = (parent) => {
    (enfantsDe[parent] ?? []).forEach((id, ordre) => {
      if (vus.has(id)) return; // garde-fou contre une boucle
      vus.add(id);
      sortie.push({ id, parent: parent === racine ? null : parent, ordre: ordre + 1 });
      visiter(id);
    });
  };
  visiter(racine);
  return sortie;
}

/** Nom de fichier sûr et stable : « Livret "Faire tiers-lieu" .pdf » → « livret-faire-tiers-lieu.pdf ». */
export function nomFichierSur(nom, defaut = "fichier") {
  const brut = sansAccents(String(nom ?? "")).toLowerCase();
  const ext = (brut.match(/\.([a-z0-9]{2,5})$/)?.[1]) ?? "";
  const base = (ext ? brut.slice(0, -(ext.length + 1)) : brut).replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 70) || defaut;
  return ext ? `${base}.${ext}` : base;
}

const HOTES_REUNION = /(^|\.)(zoom\.us|zoom\.com|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|whereby\.com|meet\.jit\.si|gotomeeting\.com|webex\.com)$/i;
/** Lien d'enregistrement ou de réunion en visio (jamais repris : réservé aux participant·es). */
export function estLienReunion(href) {
  try { return HOTES_REUNION.test(new URL(href).hostname); } catch { return false; }
}

/** Codes d'accès aux enregistrements (« Mot de passe: … », « Code secret: … ») : retirés du texte. */
export const CODES_ACCES = /\b(mot de passe|code secret|code d['’]acc[eè]s|passcode|password|code de la r[ée]union)\s*[:：]?\s*\S+/gi;

/** Numéro d'article Odoo visé par un lien interne de la base de connaissances, ou null. */
export function articleVise(href) {
  const m = String(href).match(/^(?:https?:\/\/(?:www\.)?(?:troistiers\.space|trois-tiers\.odoo\.com))?\/(?:knowledge\/article|odoo\/knowledge)\/(\d+)(?:[/?#].*)?$/i);
  return m ? Number(m[1]) : null;
}

/** Pièce jointe Odoo (/web/content/<n>?…) : son numéro, ou null. */
export function pieceJointe(href) {
  const m = String(href).match(/^(?:https?:\/\/(?:www\.)?(?:troistiers\.space|trois-tiers\.odoo\.com))?\/web\/content\/(\d+)/i);
  return m ? Number(m[1]) : null;
}

/** Pages de l'ancien site qui ont une équivalente sur le nouveau. */
const PAGES_EQUIVALENTES = {
  "/typesdemembres": "/adherer", "/accompagnateur-ice-s": "/accompagner/accompagnants", "/contactus": "/contact",
  "/event": "/agenda", "/tiers-a-tiers": "/tiers-a-tiers",
};

/**
 * Où mène un lien de l'ancien site sur le nouveau. `cibleArticle(n)` donne l'adresse d'un article importé (ou null).
 * Renvoie null quand le lien doit disparaître (on garde alors son texte).
 * @param {string} href
 * @param {(n: number) => string | null} cibleArticle
 * @param {(href: string) => string | null} [cibleFichier]
 * @returns {string | null}
 */
export function reecrireLien(href, cibleArticle, cibleFichier = () => null) {
  const h = String(href ?? "").trim();
  if (!h || h.startsWith("#") || /^javascript:/i.test(h)) return null;
  if (estLienReunion(h)) return null;
  const n = articleVise(h);
  if (n !== null) return cibleArticle(n);
  const pj = pieceJointe(h);
  if (pj !== null) return cibleFichier(h);
  if (/^mailto:/i.test(h)) return h;
  const interne = h.match(/^(?:https?:\/\/(?:www\.)?(?:troistiers\.space|trois-tiers\.odoo\.com))?(\/[^?#]*)/i);
  if (interne && (h.startsWith("/") || /troistiers\.space|trois-tiers\.odoo\.com/i.test(h))) {
    const chemin = interne[1].replace(/\/+$/, "") || "/";
    return PAGES_EQUIVALENTES[chemin] ?? null; // une page Odoo sans équivalente disparaît (l'ancien site changera d'adresse)
  }
  return /^https?:\/\//i.test(h) ? h : null;
}

/** Phrases d'introduction répétées d'un article à l'autre : jamais prises comme résumé. */
const PASSE_PARTOUT = /^(Les rendez-vous Tiers[- ]à[- ]Tiers sont des moments de partage|Retour sur l['’]échange du|Réalisé à l['’]automne)/i;

/** Premier paragraphe d'un texte Markdown, en texte brut (pour les cartes), coupé proprement. */
export function resumeDe(markdown, max = 240) {
  const blocs = String(markdown).split(/\n{2,}/).map((b) => b.trim()).filter(Boolean);
  for (const b of blocs) {
    if (/^(#|!\[|\[!\[|\||---|\*\*\*|- |\d+\. )/.test(b)) continue;
    const texte = b.replace(/^>\s?/gm, "").replace(/!\[[^\]]*\]\([^)]*\)/g, "").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
      .replace(/[*_`]/g, "").replace(/\\([\\`*_{}\[\]()#+\-.!>|])/g, "$1").replace(/\s+/g, " ").trim();
    if (texte.length < 25 || PASSE_PARTOUT.test(texte)) continue;
    if (texte.length <= max) return texte;
    const coupe = texte.slice(0, max);
    return `${coupe.slice(0, Math.max(coupe.lastIndexOf(" "), max - 30)).replace(/[\s,;:.–—-]+$/, "")}…`;
  }
  return "";
}

const echapperAttr = (s) => String(s).replace(/"/g, "&quot;");

/** Analyse le HTML d'une page d'article Odoo : icône, titre, couverture, corps. */
export function lirePageArticle(html) {
  const doc = domino.createDocument(html);
  const icone = doc.querySelector(".o_knowledge_icon")?.textContent.trim() || null;
  const titre = nettoyerTitre(doc.querySelector(".o_knowledge_article_display_name span")?.textContent ?? "")
    .replace(/^\p{Extended_Pictographic}[\p{Extended_Pictographic}‍️\s]*/u, "").trim();
  const couverture = doc.querySelector(".o_knowledge_cover img")?.getAttribute("src") || null;
  const corps = doc.querySelector(".o_knowledge_article .o_readonly");
  return { icone: icone || null, titre, couverture, corps: corps ? corps.innerHTML : "" };
}

/**
 * Prépare le corps d'un article : retire l'habillage Odoo, les sommaires et index (le site les refait), les liens et codes
 * d'enregistrements, transforme vidéos et fichiers joints en liens. Renvoie le document et la liste des ressources à copier.
 * `retraits` reçoit la description de ce qui a été enlevé pour la confidentialité.
 */
export function preparerCorps(corpsHtml, titre, retraits = []) {
  const doc = domino.createDocument(`<div id="corps">${corpsHtml}</div>`);
  const racine = doc.getElementById("corps");
  const tous = (sel) => Array.from(racine.querySelectorAll(sel));
  const blocDe = (el) => el.closest("p, blockquote, li, h1, h2, h3, h4, h5, h6, td") ?? el;
  const texteDe = (el) => (el.textContent ?? "").replace(/\u00a0/g, " ").trim();

  for (const el of tous("script, style, iframe, noscript, form, button, input, select, textarea")) el.remove();
  for (const el of tous('[data-embedded="articleIndex"], [data-embedded="tableOfContent"]')) el.remove();

  // Vidéos intégrées → vignette cliquable vers la vidéo.
  for (const el of tous('[data-embedded="video"]')) {
    let props = {};
    try { props = JSON.parse(el.getAttribute("data-embedded-props") ?? "{}"); } catch { /* ignoré */ }
    const id = String(props.videoId ?? "");
    if (props.platform === "youtube" && /^[\w-]{6,20}$/.test(id)) {
      const p = doc.createElement("p");
      p.innerHTML = `<a href="https://www.youtube.com/watch?v=${id}"><img src="https://img.youtube.com/vi/${id}/hqdefault.jpg" alt="Voir la vidéo sur YouTube"></a>`;
      el.replaceWith(p);
    } else el.remove();
  }

  // Fichiers joints intégrés → lien de téléchargement.
  for (const el of tous('[data-embedded="file"]')) {
    let f = {};
    try { f = JSON.parse(el.getAttribute("data-embedded-props") ?? "{}").fileData ?? {}; } catch { /* ignoré */ }
    if (!f.id) { el.remove(); continue; }
    const a = doc.createElement("a");
    a.setAttribute("href", `/web/content/${Number(f.id)}?${f.access_token ? `access_token=${encodeURIComponent(f.access_token)}&` : ""}download=true`);
    a.setAttribute("data-nom", f.filename ?? f.name ?? "");
    a.textContent = `📄 ${f.name ?? f.filename ?? "Document"}`;
    const p = doc.createElement("p");
    p.appendChild(a);
    (el.closest("p") ?? el).replaceWith(p);
  }

  // Enregistrements des rencontres (Zoom…) : le bloc qui les annonce disparaît avec le lien et son code.
  for (const a of tous("a[href]")) {
    if (!a.isConnected || !estLienReunion(a.getAttribute("href"))) continue;
    const bloc = blocDe(a);
    retraits.push(`lien d'enregistrement ${new URL(a.getAttribute("href")).hostname}${CODES_ACCES.test(texteDe(bloc)) ? " et son code d'accès" : ""}`);
    CODES_ACCES.lastIndex = 0;
    bloc.remove();
  }
  for (const el of tous("blockquote, p")) {
    if (el.isConnected && /^🎥\s*Vous pouvez regarder la vidéo complète/i.test(texteDe(el))) { retraits.push("annonce de l'enregistrement vidéo (réservé aux participant·es)"); el.remove(); }
  }
  // Codes d'accès restants, où qu'ils soient.
  const marcheur = doc.createTreeWalker(racine, 4 /* NodeFilter.SHOW_TEXT */);
  const textes = [];
  for (let n = marcheur.nextNode(); n; n = marcheur.nextNode()) textes.push(n);
  for (const n of textes) {
    if (CODES_ACCES.test(n.data)) { retraits.push("code d'accès"); n.data = n.data.replace(CODES_ACCES, ""); }
    CODES_ACCES.lastIndex = 0;
  }

  // Titres : le premier titre répète celui de l'article ; les autres descendent d'un niveau si le corps utilise des h1.
  const premier = racine.querySelector("h1");
  if (premier && ressemblance(texteDe(premier), titre) >= 0.6) premier.remove();
  for (const h of tous("h1, h2, h3, h4, h5, h6")) {
    for (const b of Array.from(h.querySelectorAll("b, strong, span, font, em"))) b.replaceWith(...Array.from(b.childNodes));
    if (!texteDe(h)) { // titre vide qui ne porte qu'une image
      const p = doc.createElement("p");
      for (const c of Array.from(h.childNodes)) p.appendChild(c);
      h.replaceWith(p);
    }
  }
  if (racine.querySelector("h1")) {
    for (const h of tous("h1, h2, h3, h4, h5")) {
      const nouveau = doc.createElement(`h${Number(h.tagName[1]) + 1}`);
      for (const c of Array.from(h.childNodes)) nouveau.appendChild(c);
      h.replaceWith(nouveau);
    }
  }
  // Images à l'intérieur de titres ou de liens de bouton : sorties en paragraphe propre.
  for (const img of tous("h2 img, h3 img, h4 img, h5 img, h6 img")) {
    const p = doc.createElement("p");
    img.closest("h2, h3, h4, h5, h6").after(p);
    p.appendChild(img);
  }
  for (const el of tous("font, span, small")) el.replaceWith(...Array.from(el.childNodes));
  // Paragraphes vides.
  for (const el of tous("p, div, blockquote")) {
    if (el.isConnected && !texteDe(el) && !el.querySelector("img, table, hr")) el.remove();
  }

  const ressources = [];
  for (const img of tous("img[src]")) ressources.push({ type: "image", src: img.getAttribute("src") });
  for (const a of tous("a[href]")) if (pieceJointe(a.getAttribute("href")) !== null) ressources.push({ type: "fichier", src: a.getAttribute("href"), nom: a.getAttribute("data-nom") || "" });
  return { racine, ressources };
}

/**
 * Corps préparé → Markdown. `images(src)` et `liens(href)` donnent l'adresse sur le nouveau site (ou null pour retirer).
 * @param {any} racine
 * @param {{ images?: (src: string) => string | null, liens?: (href: string) => string | null }} [options]
 * @returns {string}
 */
export function enMarkdown(racine, { images = () => null, liens = (h) => h } = {}) {
  const td = new TurndownService({ headingStyle: "atx", bulletListMarker: "-", codeBlockStyle: "fenced", emDelimiter: "*", strongDelimiter: "**", hr: "---" });
  td.remove(["script", "style", "noscript", "iframe"]);
  td.addRule("images", {
    filter: "img",
    replacement: (_c, n) => {
      const src = images(n.getAttribute("src") ?? "");
      if (!src) return "";
      const alt = (n.getAttribute("alt") ?? "").replace(/[\[\]\n]/g, " ").trim();
      const nom = (n.getAttribute("data-file-name") ?? "");
      const texte = alt && !/^(image|img)?\d*(\.\w+)?$/i.test(alt) ? alt : (nom && !/^image\.\w+$/i.test(nom) ? nom.replace(/\.\w+$/, "") : "");
      return `![${texte}](${src})`;
    },
  });
  td.addRule("liens", {
    filter: "a",
    replacement: (contenu, n) => {
      const cible = liens(n.getAttribute("href") ?? "");
      // Vignette introuvable (ex. vidéo) : le lien garde le texte de l'image.
      const alt = (n.querySelector?.("img")?.getAttribute("alt") ?? "").trim();
      const texte = contenu.trim() || (alt ? `▶ ${alt}` : "");
      if (!texte) return "";
      if (!cible) return texte;
      return `[${texte}](${cible.replace(/\)/g, "%29").replace(/ /g, "%20")})`;
    },
  });
  td.addRule("tableaux", {
    filter: "table",
    replacement: (_c, n) => {
      const lignes = Array.from(n.querySelectorAll("tr")).map((tr) => Array.from(tr.children).filter((c) => /^T[DH]$/.test(c.tagName)).map((c) => {
        const md = enMarkdown(c, { images, liens }).trim();
        // Une cellule tient sur une ligne : les listes deviennent des puces, les paragraphes sont séparés par <br>.
        return md.split(/\n+/).map((l) => l.replace(/^[-*]\s+/, "• ").replace(/^\d+\.\s+/, "• ").replace(/^#+\s+/, "").trim())
          .filter(Boolean).join("<br>").replace(/\|/g, "\\|") || " ";
      }));
      const pleines = lignes.filter((l) => l.length > 0);
      if (pleines.length === 0) return "";
      const n2 = Math.max(...pleines.map((l) => l.length));
      const ligne = (l) => `| ${[...l, ...Array(n2 - l.length).fill(" ")].join(" | ")} |`;
      return `\n\n${ligne(pleines[0])}\n| ${Array(n2).fill("---").join(" | ")} |\n${pleines.slice(1).map(ligne).join("\n")}\n\n`;
    },
  });
  const md = td.turndown(racine).replace(/\u00a0/g, " ").replace(/[ \t]+\n/g, "\n").replace(/^\\?`\s*$/gm, "").replace(/\\`(?=!\[)/g, "");
  return reparerMarkdownColle(md).replace(/\n{3,}/g, "\n\n").trim();
}

/**
 * Certains articles Odoo contiennent du Markdown coll\u00e9 tel quel comme texte (\u00ab **Sources :** \u00bb, \u00ab ## TITRE \u00bb) : une fois
 * converti, il appara\u00eetrait \u00e9chapp\u00e9 (\u00ab \*\*Sources :\*\* \u00bb). Au-del\u00e0 de quelques occurrences, on le rend lisible.
 */
export function reparerMarkdownColle(md) {
  if ((md.match(/\\\*\\\*/g) ?? []).length < 10) return md;
  return md
    .replace(/^(>\s?)?\\(#{1,6} |- |---|\d+\. |> )/gm, (_t, q = "", m) => `${q}${m}`)
    .replace(/\\([*_[\]])/g, "$1")
    // [[site](http://site)]([adresse](adresse)) : lien automatique d'Odoo pos\u00e9 sur un lien Markdown coll\u00e9.
    .replace(/\[\[([^\]]+)\]\([^)]*\)\]\(\[[^\]]*\]\(([^)\s]+)\)\)/g, "[$1]($2)");
}

/** Arbre → YAML lisible (ordre des clés fixe), sans dépendre du format par défaut de la bibliothèque. */
export function attrs(o) { return Object.fromEntries(Object.entries(o).filter(([, v]) => v !== null && v !== undefined && v !== "")); }
export { echapperAttr };
