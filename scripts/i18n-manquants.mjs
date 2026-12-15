// Liste les textes des pages publiques qui n'ont pas encore de traduction anglaise (i18n/en.yaml).
// Usage : le site tourne (npm run dev), puis `npm run i18n:manquants [adresse du site]`.
// Écrit i18n/a-traduire.yaml : chaque texte français manquant, avec une valeur vide à remplir, groupé par page.
// Une fois rempli, ses entrées se recopient dans i18n/en.yaml (relu par une personne anglophone si possible).
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { parse, stringify } from "yaml";
import { chercher, extraireTextes } from "../src/lib/traduction.ts";

const site = (process.argv[2] ?? "http://127.0.0.1:4321").replace(/\/$/, "");
const entetes = process.env.ESSAI_MOT_DE_PASSE ? { authorization: "Basic " + Buffer.from(`x:${process.env.ESSAI_MOT_DE_PASSE}`).toString("base64") } : {};
const dico = existsSync("i18n/en.yaml") ? parse(readFileSync("i18n/en.yaml", "utf8")) ?? {} : {};
const connus = new Set(Object.keys(dico).map((k) => k.replace(/\s+/g, " ").trim()));
const propre = Object.fromEntries(Object.entries(dico).filter(([, v]) => typeof v === "string" && v.trim()).map(([k, v]) => [k.replace(/\s+/g, " ").trim(), v]));

const plan = await (await fetch(`${site}/sitemap.xml`, { headers: entetes })).text();
const FIXES = new Set(["/lieux/presenter", "/actualites/opportunites", "/actualites/capitalisation"]);
const fiche = (p) => /^\/(tiers-a-tiers|projets|lieux|actualites|savoirs)\/./.test(p) && !FIXES.has(p);
// Fiches dynamiques (articles, nouvelles, projets, lieux) : leur contenu reste en français ; une de chaque sorte suffit pour le cadre.
const vues = new Set();
const pages = [...plan.matchAll(/<loc>([^<]+)<\/loc>/g)].map((m) => new URL(m[1]).pathname).filter((p) => !/^\/en(\/|$)/.test(p)).filter((p) => {
  if (!fiche(p)) return true;
  const sorte = p.split("/")[1];
  if (vues.has(sorte)) return false;
  vues.add(sorte); return true;
});

const sortie = {};
let total = 0;
for (const p of pages) {
  const r = await fetch(site + p, { headers: entetes });
  if (!r.ok) { console.error(`${p} : ${r.status}`); continue; }
  const manquants = extraireTextes(await r.text()).filter((t) => !connus.has(t) && !chercher(propre, t));
  for (const t of manquants) connus.add(t);
  if (manquants.length) { sortie[p] = Object.fromEntries(manquants.map((t) => [t, ""])); total += manquants.length; }
}
writeFileSync("i18n/a-traduire.yaml", stringify(sortie, { lineWidth: 0 }));
console.log(`${total} textes à traduire sur ${Object.keys(sortie).length} pages → i18n/a-traduire.yaml`);
