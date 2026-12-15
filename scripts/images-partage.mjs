#!/usr/bin/env node
// Images d'aperçu des liens partagés (WhatsApp, LinkedIn, Facebook…) et icônes du site.
// - public/partage/<nom>.jpg : 1200 × 630 px, tirée de chaque photo d'en-tête de data/visuels.yaml (même cadrage) ;
// - public/partage/defaut.jpg : photo de l'accueil avec le logo, pour les pages sans photo ;
// - public/apple-touch-icon.png (180 px) et public/icone-512.png : icônes pour l'écran d'accueil d'un téléphone.
// À relancer après avoir ajouté ou changé une photo. Usage : node scripts/images-partage.mjs
import { readFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import sharp from "sharp";
import { parse } from "yaml";

const racine = process.cwd();
const L = 1200, H = 630;
mkdirSync(join(racine, "public/partage"), { recursive: true });

/** Recadre en 1200 × 630, à la hauteur demandée par la position CSS (« center 55% ») : 50 % par défaut. */
async function recadrer(source, position) {
  const { width = L, height = H } = await sharp(source).metadata();
  const echelle = Math.max(L / width, H / height);
  const w = Math.round(width * echelle), h = Math.round(height * echelle);
  const pct = (v, def) => (v && /%$/.test(v) ? Number(v.slice(0, -1)) / 100 : def);
  const [px, py] = (position ?? "").split(/\s+/);
  const x = Math.round((w - L) * pct(px, 0.5)), y = Math.round((h - H) * pct(py, 0.5));
  return sharp(source).rotate().resize(w, h).extract({ left: Math.max(0, x), top: Math.max(0, y), width: L, height: H });
}

const visuels = parse(readFileSync(join(racine, "data/visuels.yaml"), "utf8")) ?? {};
const faits = new Set();
for (const v of Object.values(visuels)) {
  if (!v?.fichier || faits.has(v.fichier)) continue;
  faits.add(v.fichier);
  const nom = v.fichier.replace(/\.\w+$/, "");
  await (await recadrer(join(racine, "public/visuels", v.fichier), v.position)).jpeg({ quality: 78, mozjpeg: true })
    .toFile(join(racine, "public/partage", `${nom}.jpg`));
  console.log(`partage/${nom}.jpg`);
}

// Par défaut : l'accueil assombri en bas, le logo blanc en bas à gauche.
const accueil = visuels["/"] ?? { fichier: "accueil.jpg" };
const fond = await (await recadrer(join(racine, "public/visuels", accueil.fichier), accueil.position)).toBuffer();
const voile = Buffer.from(`<svg width="${L}" height="${H}"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0.45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.55"/></linearGradient></defs>
  <rect width="${L}" height="${H}" fill="url(#g)"/></svg>`);
const logo = await sharp(join(racine, "public/logo-trois-tiers-blanc.png")).resize(190, 190).toBuffer();
await sharp(fond).composite([{ input: voile }, { input: logo, left: 48, top: H - 190 - 36 }]).jpeg({ quality: 80, mozjpeg: true })
  .toFile(join(racine, "public/partage/defaut.jpg"));
console.log("partage/defaut.jpg");

// Icônes : le symbole du site (favicon.svg) sur son fond clair.
const svg = readFileSync(join(racine, "public/favicon.svg"));
await sharp(svg, { density: 1200 }).resize(180, 180).png().toFile(join(racine, "public/apple-touch-icon.png"));
await sharp(svg, { density: 2400 }).resize(512, 512).png().toFile(join(racine, "public/icone-512.png"));
console.log("apple-touch-icon.png, icone-512.png");
