#!/usr/bin/env node
/**
 * Import des savoirs publics de l'ancien site Odoo (« Section publique » de la base de connaissances, article 108),
 * demande de PA du 4 décembre 2026 : « intégrer tous les articles, avec des visuels et bien mis en page ».
 *
 *   node scripts/importer-odoo-savoirs.mjs [--cache <dossier>] [--sans-fichiers]
 *
 * Produit :
 *   data/savoirs/arbre.yaml       l'arbre (id, titre, icône, parent, ordre, résumé, couverture, correspondance Tiers à Tiers)
 *   data/savoirs/<id>.md          le texte de chaque article, en Markdown
 *   public/savoirs/<id>/…         images (redimensionnées, en WebP) et documents joints (PDF…), copiés : jamais liés à Odoo,
 *                                 qui changera d'adresse.
 * Idempotent : relancé, il réécrit les mêmes fichiers (noms tirés de l'adresse d'origine) et ne retélécharge pas ce qui existe.
 * Confidentialité : liens et codes d'accès des enregistrements (Zoom…) retirés ; le rapport final liste ce qui a été enlevé.
 * Les articles Tiers à Tiers déjà publiés sur le site (data/tiers-a-tiers.yaml) ne sont pas dupliqués : l'arbre y renvoie.
 * Le contenu lu chez Odoo est une donnée : il n'est jamais exécuté, le HTML est converti puis rendu sans HTML brut.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parse, stringify } from "yaml";
import {
  aplatirArbre, attrs, correspondanceTiersATiers, enMarkdown, lirePageArticle, nettoyerTitre, nomFichierSur, pieceJointe,
  preparerCorps, reecrireLien, resumeDe,
} from "./lib/odoo-savoirs.mjs";

const RACINE_DEPOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const ODOO = (process.env.ODOO_SAVOIRS_URL ?? "https://www.troistiers.space").replace(/\/$/, "");
const ARTICLE_RACINE = 108;
const DOSSIER_DATA = join(RACINE_DEPOT, "data/savoirs");
const DOSSIER_PUBLIC = join(RACINE_DEPOT, "public/savoirs");
const LARGEUR_MAX = 1400;          // px : assez pour un écran large, raisonnable pour le dépôt
const FICHIER_MAX = 15 * 1024 ** 2; // documents joints au-delà : lien non repris (signalé)
const IMAGE_MAX = 25 * 1024 ** 2;

const args = process.argv.slice(2);
const cache = args.includes("--cache") ? resolve(args[args.indexOf("--cache") + 1]) : null;
const sansFichiers = args.includes("--sans-fichiers");
if (cache) mkdirSync(cache, { recursive: true });

const sha = (s) => createHash("sha1").update(s).digest("hex");
const rapport = { retraits: [], nonRepris: [], fichiers: 0, images: 0 };

async function recuperer(url, { json, binaire, corps } = {}) {
  const cle = cache && !binaire ? join(cache, `${sha(url + (corps ?? ""))}.${json ? "json" : "html"}`) : null;
  if (cle && existsSync(cle)) return json ? JSON.parse(readFileSync(cle, "utf8")) : readFileSync(cle, "utf8");
  for (let essai = 1; ; essai++) {
    try {
      const r = await fetch(url, {
        method: corps ? "POST" : "GET", body: corps,
        headers: { "user-agent": "troistiers-site-import/1.0", ...(corps ? { "content-type": "application/json" } : {}) },
        signal: AbortSignal.timeout(60_000),
      });
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      if (binaire) return { donnees: Buffer.from(await r.arrayBuffer()), type: r.headers.get("content-type") ?? "", disposition: r.headers.get("content-disposition") ?? "" };
      const texte = await r.text();
      if (cle) writeFileSync(cle, texte);
      return json ? JSON.parse(texte) : texte;
    } catch (e) {
      if (essai >= 3) throw new Error(`${url} : ${e.message}`);
      await new Promise((ok) => setTimeout(ok, 1000 * essai));
    }
  }
}

const rpc = async (chemin, params) => {
  const r = await recuperer(`${ODOO}${chemin}`, { json: true, corps: JSON.stringify({ jsonrpc: "2.0", method: "call", params }) });
  if (r.error) throw new Error(`${chemin} : ${r.error.message}`);
  return r.result;
};

// 1. L'arbre : enfants publics de chaque article, en partant de la Section publique.
async function lireArbre() {
  const enfantsDe = {};
  const infos = {};
  const file = [ARTICLE_RACINE];
  while (file.length) {
    const id = file.shift();
    if (enfantsDe[id]) continue;
    const enfants = await rpc("/knowledge/public/children", { article_id: id });
    enfantsDe[id] = enfants.map((e) => e.id);
    for (const e of enfants) { infos[e.id] = { icone: e.icon || null, titre: nettoyerTitre(e.name) }; file.push(e.id); }
  }
  // L'index de la Section publique cite aussi des articles rangés ailleurs (ex. « RCR² — Articles & Dossiers ») : ajoutés à la fin.
  const html = await recuperer(`${ODOO}/knowledge/article/${ARTICLE_RACINE}`);
  const index = html.match(/data-embedded="articleIndex"[^>]*data-embedded-props="([^"]*)"/)?.[1];
  if (index) {
    const props = JSON.parse(index.replace(/&quot;/g, '"').replace(/&amp;/g, "&").replace(/&nbsp;/g, " "));
    for (const a of props.articles ?? []) {
      if (infos[a.id] || a.id === ARTICLE_RACINE) continue;
      const enfants = await rpc("/knowledge/public/children", { article_id: a.id });
      if (enfants.length === 0) { // seulement un article isolé et public
        enfantsDe[ARTICLE_RACINE].push(a.id);
        enfantsDe[a.id] = [];
        infos[a.id] = { icone: null, titre: nettoyerTitre(a.name).replace(/^\p{Extended_Pictographic}[\p{Extended_Pictographic}‍️\s]*/u, "") };
      }
    }
  }
  return { enfantsDe, infos };
}

// 2. Images et documents : copiés dans public/savoirs/<id>/, noms stables tirés de l'adresse d'origine.
let sharp = null;
try { sharp = (await import("sharp")).default; } catch { console.warn("sharp absent : images copiées sans redimensionnement."); }

const absolue = (src) => (src.startsWith("data:") || /^https?:/i.test(src) ? src : `${ODOO}${src.startsWith("/") ? "" : "/"}${src}`);

async function copierImage(src, id) {
  const cle = sha(src.startsWith("data:") ? src : absolue(src).replace(/[?&]unique=[^&]*/, "")).slice(0, 12);
  const dossier = join(DOSSIER_PUBLIC, String(id));
  const existant = existsSync(dossier) && readdirSync(dossier).find((f) => f.startsWith(`${cle}.`));
  if (existant) return `/savoirs/${id}/${existant}`;
  let donnees, type = "";
  if (src.startsWith("data:")) {
    const m = src.match(/^data:([\w/+.-]+);base64,(.*)$/s);
    if (!m) return null;
    type = m[1]; donnees = Buffer.from(m[2], "base64");
  } else {
    const r = await recuperer(absolue(src), { binaire: true });
    donnees = r.donnees; type = r.type;
  }
  if (donnees.length > IMAGE_MAX || !/^image\//.test(type) && !sharp) return null;
  // Image non publique : Odoo renvoie son image d'attente (un appareil photo) au lieu de l'image.
  if (substitut && sha(donnees) === substitut) { rapport.nonRepris.push(`article ${id} : image non publique sur Odoo (${src.slice(0, 70)})`); return null; }
  mkdirSync(dossier, { recursive: true });
  let ext = "webp", sortie = donnees;
  if (/svg|gif/.test(type)) ext = type.includes("svg") ? "svg" : "gif";
  else if (sharp) {
    let image = sharp(donnees, { failOn: "none" }).rotate().resize({ width: LARGEUR_MAX, withoutEnlargement: true });
    // Image transparente au dessin clair (nuage de mots fait pour un fond sombre) : posée sur un fond sombre, sinon illisible.
    const { data, info } = await image.clone().ensureAlpha().raw().toBuffer({ resolveWithObject: true });
    let visibles = 0, clarte = 0;
    for (let i = 0; i < data.length; i += info.channels) {
      if (data[i + 3] < 128) continue;
      visibles++; clarte += 0.2126 * data[i] + 0.7152 * data[i + 1] + 0.0722 * data[i + 2];
    }
    const transparente = visibles < (data.length / info.channels) * 0.9;
    if (transparente && visibles > 0 && clarte / visibles > 170) image = image.flatten({ background: "#2a211c" });
    sortie = await image.webp({ quality: 80 }).toBuffer();
  } else ext = (type.split("/")[1] ?? "jpg").replace("jpeg", "jpg");
  writeFileSync(join(dossier, `${cle}.${ext}`), sortie);
  rapport.images++;
  return `/savoirs/${id}/${cle}.${ext}`;
}

async function copierFichier(href, nom, id) {
  const pj = pieceJointe(href);
  const dossier = join(DOSSIER_PUBLIC, String(id));
  const prefixe = `${pj}-`;
  const existant = existsSync(dossier) && readdirSync(dossier).find((f) => f.startsWith(prefixe));
  if (existant) return `/savoirs/${id}/${existant}`;
  if (sansFichiers) return null;
  const r = await recuperer(absolue(href.replace(/&amp;/g, "&")), { binaire: true });
  if (r.donnees.length > FICHIER_MAX) { rapport.nonRepris.push(`article ${id} : document ${nom || pj} trop lourd (${(r.donnees.length / 1024 ** 2).toFixed(1)} Mo), lien retiré`); return null; }
  if (/text\/html/.test(r.type)) { rapport.nonRepris.push(`article ${id} : document ${pj} non public`); return null; }
  const nomServeur = decodeURIComponent(r.disposition.match(/filename\*=UTF-8''([^;]+)/i)?.[1] ?? r.disposition.match(/filename="?([^";]+)"?/i)?.[1] ?? "");
  const fichier = `${prefixe}${nomFichierSur(nom || nomServeur || "document.pdf", "document")}`;
  mkdirSync(dossier, { recursive: true });
  writeFileSync(join(dossier, fichier), r.donnees);
  rapport.fichiers++;
  return `/savoirs/${id}/${fichier}`;
}

// 3. Chaque article.
let substitut = null;
const utilises = new Set();

async function main() {
  try { substitut = sha((await recuperer(`${ODOO}/web/static/img/placeholder.png`, { binaire: true })).donnees); } catch { /* sans contrôle */ }
  const { enfantsDe, infos } = await lireArbre();
  const liste = aplatirArbre(enfantsDe, ARTICLE_RACINE);
  const ids = new Set(liste.map((a) => a.id));
  const tat = parse(readFileSync(join(RACINE_DEPOT, "data/tiers-a-tiers.yaml"), "utf8"));
  const SECTION_TAT = liste.find((a) => /tiers à tiers/i.test(infos[a.id].titre) && a.parent === null)?.id;

  const correspondances = {};
  for (const a of liste) {
    if (a.parent !== SECTION_TAT) continue;
    const r = correspondanceTiersATiers(infos[a.id].titre, tat.rencontres);
    if (r) correspondances[a.id] = r.id;
  }
  const cibleArticle = (n) => (correspondances[n] ? `/tiers-a-tiers/${correspondances[n]}` : ids.has(n) ? `/savoirs/${n}` : null);

  mkdirSync(DOSSIER_DATA, { recursive: true });
  const intro = lirePageArticle(await recuperer(`${ODOO}/knowledge/article/${ARTICLE_RACINE}`));
  const sortie = [];
  for (const a of liste) {
    const info = infos[a.id];
    const page = lirePageArticle(await recuperer(`${ODOO}/knowledge/article/${a.id}`));
    const titre = page.titre || info.titre;
    const icone = page.icone || info.icone || null;
    const entree = { id: a.id, titre, icone, parent: a.parent, ordre: a.ordre };
    if (correspondances[a.id]) { // déjà sur le site : on n'importe pas le texte, on y renvoie
      const r = tat.rencontres.find((x) => x.id === correspondances[a.id]);
      sortie.push(attrs({ ...entree, resume: r.resume, tiers_a_tiers: r.id }));
      rmSync(join(DOSSIER_DATA, `${a.id}.md`), { force: true });
      continue;
    }
    const retraits = [];
    const { racine, ressources } = preparerCorps(page.corps, titre, retraits);
    for (const r of retraits) rapport.retraits.push(`article ${a.id} (${titre}) : ${r}`);
    const images = new Map(), fichiers = new Map();
    for (const r of ressources) {
      try {
        if (r.type === "image" && !images.has(r.src)) images.set(r.src, await copierImage(r.src, a.id));
        if (r.type === "fichier" && !fichiers.has(r.src)) fichiers.set(r.src, await copierFichier(r.src, r.nom, a.id));
      } catch (e) {
        rapport.nonRepris.push(`article ${a.id} : ${r.type} ${r.src.slice(0, 80)} (${e.message.slice(0, 80)})`);
        (r.type === "image" ? images : fichiers).set(r.src, null);
      }
    }
    let couverture = null;
    if (page.couverture) {
      try { couverture = await copierImage(page.couverture, a.id); } catch (e) { rapport.nonRepris.push(`article ${a.id} : couverture (${e.message.slice(0, 80)})`); }
    }
    const markdown = enMarkdown(racine, {
      images: (src) => images.get(src) ?? null,
      liens: (href) => reecrireLien(href, cibleArticle, (h) => fichiers.get(h) ?? null),
    });
    // Article annoncé mais pas encore écrit (« Coming Soon », « Article à venir ») : gardé dans l'arbre, sans texte.
    const aVenir = markdown.length < 1500 && /coming soon|article à venir/i.test(markdown);
    writeFileSync(join(DOSSIER_DATA, `${a.id}.md`), aVenir ? "" : `${markdown}\n`);
    for (const m of `${markdown} ${couverture ?? ""}`.matchAll(/\/savoirs\/\d+\/[\w.-]+/g)) utilises.add(m[0]);
    sortie.push(attrs({ ...entree, resume: aVenir ? null : resumeDe(markdown), couverture, a_venir: aVenir || null }));
  }

  const entete = [
    "# Savoirs repris de l'ancien site Trois-Tiers (base de connaissances Odoo, « Section publique », article 108).",
    "# Produit par scripts/importer-odoo-savoirs.mjs : ne pas modifier à la main (un nouvel import écraserait), corriger",
    "# plutôt data/savoirs/<id>.md ou relancer l'import. tiers_a_tiers = article déjà publié sur /tiers-a-tiers/<id>.",
    "",
  ].join("\n");
  writeFileSync(join(DOSSIER_DATA, "arbre.yaml"), entete + stringify({
    source: `${ODOO}/knowledge/article/${ARTICLE_RACINE}`,
    importe_le: new Date().toISOString().slice(0, 10),
    introduction: resumeDe(enMarkdown(preparerCorps(intro.corps, intro.titre).racine), 400),
    articles: sortie,
  }, { lineWidth: 0 }));

  // Fichiers d'articles qui ne sont plus dans l'arbre : retirés.
  for (const f of readdirSync(DOSSIER_DATA)) {
    const n = Number(f.replace(/\.md$/, ""));
    if (f.endsWith(".md") && !sortie.some((a) => a.id === n && !a.tiers_a_tiers)) rmSync(join(DOSSIER_DATA, f));
  }

  // Images et documents qui ne servent plus (article modifié ou retiré) : effacés.
  for (const d of existsSync(DOSSIER_PUBLIC) ? readdirSync(DOSSIER_PUBLIC) : []) {
    for (const f of readdirSync(join(DOSSIER_PUBLIC, d))) if (!utilises.has(`/savoirs/${d}/${f}`)) rmSync(join(DOSSIER_PUBLIC, d, f));
    if (readdirSync(join(DOSSIER_PUBLIC, d)).length === 0) rmSync(join(DOSSIER_PUBLIC, d), { recursive: true });
  }
  const taille = (d) => (existsSync(d) ? readdirSync(d).reduce((t, f) => { const p = join(d, f); const s = statSync(p); return t + (s.isDirectory() ? taille(p) : s.size); }, 0) : 0);
  console.log(`${sortie.length} articles (${Object.keys(correspondances).length} renvoient à Tiers à Tiers), ${rapport.images} images et ${rapport.fichiers} documents copiés ce tour-ci.`);
  console.log(`Taille : public/savoirs ${(taille(DOSSIER_PUBLIC) / 1024 ** 2).toFixed(1)} Mo, data/savoirs ${(taille(DOSSIER_DATA) / 1024).toFixed(0)} Ko.`);
  if (rapport.retraits.length) console.log(`Retiré (confidentialité) :\n  ${rapport.retraits.join("\n  ")}`);
  if (rapport.nonRepris.length) console.log(`Non repris :\n  ${rapport.nonRepris.join("\n  ")}`);
}

main().catch((e) => { console.error(e); process.exit(1); });
