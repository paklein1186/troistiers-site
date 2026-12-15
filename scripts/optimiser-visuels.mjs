#!/usr/bin/env node
// Photos d'en-tête : tire de chaque public/visuels/<nom>.jpg|png une version <nom>.webp plus légère, que le site sert
// à la place (src/lib/visuels.ts). Le petit côté est ramené à 640 px au plus (la photo s'affiche sur environ 420 px de large,
// une fois et demie sur un écran haute définition). Les originaux restent : relancer après avoir ajouté ou changé une photo.
// Usage : node scripts/optimiser-visuels.mjs
import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import sharp from "sharp";

const dossier = join(process.cwd(), "public/visuels");
let avant = 0, apres = 0;
for (const f of readdirSync(dossier).filter((n) => /\.(jpe?g|png)$/i.test(n)).sort()) {
  const source = join(dossier, f);
  const cible = join(dossier, f.replace(/\.(jpe?g|png)$/i, ".webp"));
  const { width = 0, height = 0 } = await sharp(source).metadata();
  const petit = Math.min(width, height);
  const facteur = petit > 640 ? 640 / petit : 1;
  await sharp(source).rotate().resize(Math.round(width * facteur), Math.round(height * facteur)).webp({ quality: 66 }).toFile(cible);
  const a = statSync(source).size, b = statSync(cible).size;
  avant += a; apres += b;
  console.log(`${f} : ${Math.round(a / 1024)} Ko → ${Math.round(b / 1024)} Ko`);
}
console.log(`Total : ${Math.round(avant / 1024)} Ko → ${Math.round(apres / 1024)} Ko`);
