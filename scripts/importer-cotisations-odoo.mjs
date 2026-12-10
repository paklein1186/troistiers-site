#!/usr/bin/env node
// Charge dans la base Trois-Tiers la liste des cotisations payées sur l'ancien système (Odoo), pour la reprise
// (option C de PA du 10/12/2026 ; migration 20261210170000_reprise_odoo.sql). Le fichier reste sur votre ordinateur :
// il n'est jamais versé dans le dépôt. Les lignes déjà chargées sont mises à jour (même référence) ; une reprise déjà
// notée par la coordination n'est pas touchée.
//
// Usage :  node --env-file=.env scripts/importer-cotisations-odoo.mjs <export Odoo .xlsx ou .csv> [--a-blanc]
// Export Odoo attendu (Abonnements › liste › Exporter) : Référence de commande, Client, Date de début, Prochaine facture,
// Date de fin, Récurrent total, Plan récurrent, Statut d'abonnement. --a-blanc : lit et compte, n'écrit rien.
import { readFileSync } from "node:fs";
import { inflateRawSync } from "node:zlib";

// --a-blanc peut venir avant ou après le nom du fichier.
const args = process.argv.slice(2);
const aBlanc = args.includes("--a-blanc");
const inconnues = args.filter((a) => a.startsWith("--") && a !== "--a-blanc");
if (inconnues.length) { console.error(`Option inconnue : ${inconnues.join(", ")} (seule --a-blanc existe).`); process.exit(1); }
const fichier = args.find((a) => !a.startsWith("--"));
if (!fichier) { console.error("Indiquez le fichier exporté d'Odoo (.xlsx ou .csv)."); process.exit(1); }

// --- Lecture d'un .xlsx sans dépendance (zip : sharedStrings + première feuille) ---
function lireZip(buf) {
  const fichiers = {};
  let fin = buf.length - 22;
  while (fin >= 0 && buf.readUInt32LE(fin) !== 0x06054b50) fin--;
  if (fin < 0) throw new Error("fichier .xlsx illisible");
  let p = buf.readUInt32LE(fin + 16);
  const n = buf.readUInt16LE(fin + 10);
  for (let i = 0; i < n; i++) {
    const methode = buf.readUInt16LE(p + 10), taille = buf.readUInt32LE(p + 20);
    const lNom = buf.readUInt16LE(p + 28), lExtra = buf.readUInt16LE(p + 30), lCom = buf.readUInt16LE(p + 32);
    const local = buf.readUInt32LE(p + 42);
    const nom = buf.toString("utf8", p + 46, p + 46 + lNom);
    const debut = local + 30 + buf.readUInt16LE(local + 26) + buf.readUInt16LE(local + 28);
    const brut = buf.subarray(debut, debut + taille);
    fichiers[nom] = (methode === 8 ? inflateRawSync(brut) : brut).toString("utf8");
    p += 46 + lNom + lExtra + lCom;
  }
  return fichiers;
}
const xml = (s) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, "&");
function lireXlsx(buf) {
  const z = lireZip(buf);
  const partages = [...(z["xl/sharedStrings.xml"] ?? "").matchAll(/<si>([\s\S]*?)<\/si>/g)]
    .map((m) => xml([...m[1].matchAll(/<t[^>]*>([\s\S]*?)<\/t>/g)].map((t) => t[1]).join("")));
  const feuille = z["xl/worksheets/sheet1.xml"] ?? Object.entries(z).find(([k]) => k.startsWith("xl/worksheets/"))?.[1];
  if (!feuille) throw new Error("aucune feuille dans le fichier");
  const col = (ref) => [...ref.replace(/\d+/g, "")].reduce((a, c) => a * 26 + c.charCodeAt(0) - 64, 0) - 1;
  return [...feuille.matchAll(/<row[^>]*>([\s\S]*?)<\/row>/g)].map((r) => {
    const ligne = [];
    for (const c of r[1].matchAll(/<c r="([A-Z]+\d+)"([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const type = /t="(\w+)"/.exec(c[2])?.[1];
      const v = /<v>([\s\S]*?)<\/v>/.exec(c[3] ?? "")?.[1];
      const t = /<t[^>]*>([\s\S]*?)<\/t>/.exec(c[3] ?? "")?.[1];
      ligne[col(c[1])] = type === "s" ? partages[Number(v)] : type === "inlineStr" ? xml(t ?? "") : v === undefined ? null : type === "str" ? xml(v) : Number(v);
    }
    return ligne;
  });
}
function lireCsv(texte) {
  const lignes = []; let ligne = [], champ = "", guillemets = false;
  const sep = (texte.split("\n")[0].match(/;/g)?.length ?? 0) > (texte.split("\n")[0].match(/,/g)?.length ?? 0) ? ";" : ",";
  for (let i = 0; i < texte.length; i++) {
    const c = texte[i];
    if (guillemets) { if (c === '"' && texte[i + 1] === '"') { champ += '"'; i++; } else if (c === '"') guillemets = false; else champ += c; }
    else if (c === '"') guillemets = true;
    else if (c === sep) { ligne.push(champ); champ = ""; }
    else if (c === "\n") { ligne.push(champ.replace(/\r$/, "")); lignes.push(ligne); ligne = []; champ = ""; }
    else champ += c;
  }
  if (champ || ligne.length) { ligne.push(champ); lignes.push(ligne); }
  return lignes;
}

// --- Traduction des lignes ---
const buf = readFileSync(fichier);
const lignes = fichier.toLowerCase().endsWith(".csv") ? lireCsv(buf.toString("utf8").replace(/^﻿/, "")) : lireXlsx(buf);
const entete = (lignes.shift() ?? []).map((h) => String(h ?? "").trim().toLowerCase());
const idx = (...noms) => entete.findIndex((h) => noms.includes(h));
const C = {
  reference: idx("référence de commande", "reference de commande", "référence", "order reference"),
  client: idx("client", "customer"),
  debut: idx("date de début", "start date"),
  prochaine: idx("prochaine facture", "next invoice"),
  fin: idx("date de fin", "end date"),
  montant: idx("récurrent total", "recurring total"),
  plan: idx("plan récurrent", "recurring plan"),
  statut: idx("statut d'abonnement", "subscription status"),
};
if (C.reference < 0 || C.client < 0) { console.error("Colonnes « Référence de commande » et « Client » introuvables."); process.exit(1); }
const date = (v) => {
  if (v === null || v === undefined || v === "") return null;
  if (typeof v === "number") return new Date(Date.UTC(1899, 11, 30) + Math.round(v) * 86400000).toISOString().slice(0, 10);
  const s = String(v).trim();
  const fr = /^(\d{1,2})\/(\d{1,2})\/(\d{4})/.exec(s);
  if (fr) return `${fr[3]}-${fr[2].padStart(2, "0")}-${fr[1].padStart(2, "0")}`;
  return /^\d{4}-\d{2}-\d{2}/.test(s) ? s.slice(0, 10) : null;
};
const nombre = (v) => (v === null || v === undefined || v === "" ? null : Number(String(v).replace(",", ".").replace(/[^\d.-]/g, "")) || null);
const texte = (v) => (v === null || v === undefined || String(v).trim() === "" ? null : String(v).trim());
const cotisations = lignes
  .filter((l) => texte(l[C.reference]) && texte(l[C.client]))
  .map((l) => ({
    reference: texte(l[C.reference]), client: texte(l[C.client]),
    montant: C.montant < 0 ? null : nombre(l[C.montant]), plan: C.plan < 0 ? null : texte(l[C.plan]),
    statut: C.statut < 0 ? null : texte(l[C.statut]),
    debut: C.debut < 0 ? null : date(l[C.debut]), prochaine_facture: C.prochaine < 0 ? null : date(l[C.prochaine]),
    fin: C.fin < 0 ? null : date(l[C.fin]),
  }));
const structures = cotisations.filter((c) => c.client.includes(",")).length;
console.log(`${cotisations.length} cotisations lues (${structures} au nom d'une structure, ${cotisations.length - structures} au nom d'une personne).`);
if (aBlanc) { console.log("À blanc : rien n'est écrit."); process.exit(0); }

// --- Écriture (upsert par référence ; repris_le et repris_message ne sont pas envoyés, donc gardés) ---
const url = process.env.TT_BASE_URL?.replace(/\/$/, ""), cle = process.env.TT_BASE_SERVICE_KEY;
if (!url || !cle) { console.error("TT_BASE_URL et TT_BASE_SERVICE_KEY manquent (lancez avec --env-file=.env)."); process.exit(1); }
const r = await fetch(`${url}/rest/v1/cotisations_odoo?on_conflict=reference`, {
  method: "POST",
  headers: { apikey: cle, Authorization: `Bearer ${cle}`, "Content-Type": "application/json", Prefer: "resolution=merge-duplicates,return=minimal" },
  body: JSON.stringify(cotisations),
});
if (!r.ok) { console.error(`La base a refusé (${r.status}) : ${(await r.text()).slice(0, 300)}`); process.exit(1); }
console.log("Chargé dans la base Trois-Tiers (table cotisations_odoo).");
