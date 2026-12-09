/**
 * Chantiers, étape 1 du pont : rapprochement des identités (handbook du 8/12).
 *
 * Le site cherche, pour chaque code de personne du Pilote, les comptes ChangeTheGame qui lui ressemblent (membres de la
 * guilde Trois-Tiers lus chez CTG avec le jeton d'un·e admin, personnes déjà connues de la base) ; et pour chaque lieu ou
 * organisation cité, les fiches qui lui ressemblent (lieux de Space2, guildes et organisations de CTG). Il ne fait que
 * proposer, avec un score : la coordination valide. Rien n'est écrit dans ChangeTheGame.
 */
import { env, guildeCtg } from "./ctg";
import { urlRestCtg } from "./prix-ctg";

export interface Candidat { id: string; nom: string; score: number; raison: string }
export interface CandidatEntite extends Candidat { cible: "ctg_guild" | "ctg_company" | "space2_lieu" | "ctg_territoire" }
export interface Compte { id: string; nom: string }
export interface Fiche { cible: CandidatEntite["cible"]; id: string; nom: string; commune?: string | null; niveau?: string | null }

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Minuscules, sans accents ni ponctuation, espaces réduits. */
export function normaliser(s: string | null | undefined): string {
  return (s ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
    .replace(/[^a-z0-9]+/g, " ").trim();
}
const mots = (s: string) => normaliser(s).split(" ").filter(Boolean);

/** Initiales d'un nom (« Pierre-Alexandre Klein » → « pak »). */
export function initiales(nom: string): string {
  return mots(nom).map((m) => m[0]).join("");
}

/**
 * Ressemblance entre un code de personne du Pilote (code court et libellé, ex. « pa » / « P-A ») et le nom d'un compte.
 * Score de 0 à 1, avec la raison principale.
 */
export function scorePersonne(code: string, libelle: string | null, nom: string): { score: number; raison: string } {
  const n = mots(nom);
  if (!n.length) return { score: 0, raison: "" };
  const lib = mots(libelle ?? "");
  const c = normaliser(code).replace(/ /g, "");
  const nomJoint = n.join(" ");
  if (lib.length && lib.join(" ") === nomJoint) return { score: 1, raison: "même nom" };
  let meilleur = { score: 0, raison: "" };
  const garder = (score: number, raison: string) => { if (score > meilleur.score) meilleur = { score, raison }; };
  if (lib.length) {
    const communs = lib.filter((m) => n.includes(m));
    if (communs.length === lib.length && lib.length >= 2) garder(0.9, "nom complet retrouvé");
    else if (communs.length) {
      // Le libellé est souvent le seul prénom (« Yann ») : prénom identique au premier mot du compte.
      garder(lib[0] === n[0] ? 0.7 : 0.45 + 0.1 * Math.min(communs.length, 2), lib[0] === n[0] ? "même prénom" : "mot en commun");
    } else if (lib.length === 1 && n[0].startsWith(lib[0]) && lib[0].length >= 3) {
      garder(0.55, "début du prénom");
    }
    const initLib = lib.join("");   // « P-A » → « pa »
    if (initLib.length >= 2 && initLib.length <= 4 && initiales(nom).startsWith(initLib)) garder(0.6, "initiales");
  }
  if (c.length >= 2 && c.length <= 4) {
    const ini = initiales(nom);
    if (ini === c) garder(0.65, "initiales du code");
    else if (ini.startsWith(c)) garder(0.5, "initiales du code");
  }
  if (c.length >= 3 && n[0] === c) garder(0.7, "code = prénom");
  return meilleur;
}

/** Ressemblance entre deux noms de lieu ou d'organisation (mots significatifs en commun). */
const VIDES = new Set(["de", "du", "des", "la", "le", "les", "l", "d", "et", "a", "au", "aux", "en", "asbl", "srl", "sprl", "scrl", "sc", "the", "of"]);
export function scoreEntite(nom: string, autre: string): { score: number; raison: string } {
  const a = normaliser(nom); const b = normaliser(autre);
  if (!a || !b) return { score: 0, raison: "" };
  if (a === b) return { score: 1, raison: "même nom" };
  const ma = mots(nom).filter((m) => !VIDES.has(m)); const mb = mots(autre).filter((m) => !VIDES.has(m));
  if (!ma.length || !mb.length) return { score: 0, raison: "" };
  const communs = ma.filter((m) => mb.includes(m));
  if (!communs.length) return { score: 0, raison: "" };
  const jaccard = communs.length / new Set([...ma, ...mb]).size;
  const contenu = communs.length === Math.min(ma.length, mb.length);
  const score = Math.min(0.95, contenu ? 0.6 + 0.35 * jaccard : 0.25 + 0.5 * jaccard);
  return { score: Math.round(score * 100) / 100, raison: contenu ? "nom contenu dans l'autre" : `${communs.length} mot(s) en commun` };
}

/** Les meilleurs candidats (score ≥ seuil), du plus probable au moins probable. */
export function meilleurs<T extends Candidat>(liste: T[], n = 3, seuil = 0.3): T[] {
  return liste.filter((c) => c.score >= seuil).sort((x, y) => y.score - x.score || x.nom.localeCompare(y.nom)).slice(0, n);
}

export function candidatsPersonne(code: string, libelle: string | null, comptes: Compte[]): Candidat[] {
  const vus = new Map<string, Candidat>();
  for (const c of comptes) {
    if (!UUID.test(c.id) || !c.nom) continue;
    const { score, raison } = scorePersonne(code, libelle, c.nom);
    const deja = vus.get(c.id);
    if (!deja || deja.score < score) vus.set(c.id, { id: c.id, nom: c.nom, score, raison });
  }
  return meilleurs([...vus.values()]);
}

/**
 * Candidats pour un nom cité. `indices` : autres textes qui parlent du même endroit (titres des missions qui le citent).
 * Le Pilote range souvent la commune dans le champ « lieu » (« Andenne ») et le nom du lieu dans le titre de la mission
 * (« Le Phare (Andenne) ») : on compare donc aussi les titres, et une fiche située dans cette commune gagne des points.
 */
export function candidatsEntite(libelle: string, fiches: Fiche[], indices: string[] = []): CandidatEntite[] {
  const textes = [libelle, ...indices.flatMap((t) => [t, t.replace(/\([^)]*\)/g, " "), ...(t.match(/\(([^)]*)\)/g) ?? []).map((x) => x.slice(1, -1))])]
    .map((t) => t.trim()).filter((t, i, l) => t && l.indexOf(t) === i);
  const cle = normaliser(libelle);
  return meilleurs(fiches.map((f) => {
    let meilleur = { score: 0, raison: "" };
    for (const t of textes) {
      const r = scoreEntite(t, f.nom);
      if (r.score > meilleur.score) meilleur = t === libelle ? r : { score: r.score, raison: `${r.raison} (titre de la mission)` };
    }
    if (f.commune && normaliser(f.commune) === cle) {
      meilleur = meilleur.score > 0
        ? { score: Math.min(0.98, Math.round((meilleur.score + 0.25) * 100) / 100), raison: `${meilleur.raison}, même commune` }
        : { score: 0.4, raison: "même commune" };
    }
    return { cible: f.cible, id: f.id, nom: f.nom, ...meilleur };
  }), 4, 0.35);
}

/** Un candidat est « sûr » s'il dépasse 0,85 et devance le suivant d'au moins 0,15 (affichage seulement). */
export const candidatSur = (c: Pick<Candidat, "score">[]) => c.length > 0 && c[0].score >= 0.85 && (c.length === 1 || c[0].score - c[1].score >= 0.15);

/** Membres de la guilde Trois-Tiers et leur nom public, lus chez CTG avec le jeton d'un·e admin de la guilde. */
export async function membresGuilde(jeton: string, f: typeof fetch = fetch): Promise<Compte[]> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE"); const guilde = guildeCtg();
  if (!rest || !cle || !UUID.test(guilde)) throw new Error("ChangeTheGame non configuré (CTG_ISSUER, CTG_CLE_PUBLIQUE, CTG_GUILD_ID)");
  const h = { apikey: cle, authorization: `Bearer ${jeton}` };
  const r = await f(`${rest}/guild_members?guild_id=eq.${guilde}&select=user_id`, { headers: h, signal: AbortSignal.timeout(10000) });
  if (!r.ok) throw new Error(`membres de la guilde ${r.status}`);
  const ids = [...new Set(((await r.json()) as { user_id?: string }[]).map((m) => m.user_id).filter((x): x is string => !!x && UUID.test(x)))];
  const comptes: Compte[] = [];
  for (let i = 0; i < ids.length; i += 80) {
    const lot = ids.slice(i, i + 80);
    const p = await f(`${rest}/profiles_public?user_id=in.(${lot.join(",")})&select=user_id,name`, { headers: h, signal: AbortSignal.timeout(10000) });
    if (!p.ok) throw new Error(`profils ${p.status}`);
    for (const x of (await p.json()) as { user_id?: string; name?: string }[]) {
      if (x.user_id && x.name?.trim()) comptes.push({ id: x.user_id, nom: x.name.trim() });
    }
  }
  return comptes;
}

/** Guildes et organisations de CTG dont le nom contient un mot significatif du libellé (au plus 8 de chaque). */
export async function fichesCtgProches(libelle: string, jeton: string, f: typeof fetch = fetch): Promise<Fiche[]> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle) return [];
  const mot = mots(libelle).filter((m) => !VIDES.has(m) && m.length >= 3).sort((a, b) => b.length - a.length)[0];
  if (!mot) return [];
  const h = { apikey: cle, authorization: `Bearer ${jeton}` };
  const motif = encodeURIComponent(`*${mot}*`);
  const lire = async (table: string, filtre: string, cible: Fiche["cible"]) => {
    const r = await f(`${rest}/${table}?name=ilike.${motif}${filtre}&select=id,name&limit=8`, { headers: h, signal: AbortSignal.timeout(8000) });
    if (!r.ok) return [];
    return ((await r.json()) as { id?: string; name?: string }[])
      .filter((x) => x.id && x.name).map((x) => ({ cible, id: String(x.id), nom: String(x.name) }));
  };
  const [g, c] = await Promise.all([lire("guilds", "&is_deleted=eq.false", "ctg_guild"), lire("companies", "&is_deleted=eq.false", "ctg_company")]);
  return [...g, ...c];
}

export const LIBELLE_CIBLE: Record<CandidatEntite["cible"], string> = {
  ctg_guild: "Guilde ChangeTheGame", ctg_company: "Organisation ChangeTheGame", space2_lieu: "Lieu",
  ctg_territoire: "Territoire ChangeTheGame",
};

/** Niveaux des territoires de ChangeTheGame, en français. */
export const NIVEAU_TERRITOIRE: Record<string, string> = {
  TOWN: "commune", LOCALITY: "localité", PROVINCE: "province", REGION: "région", BIOREGION: "biorégion",
  NATIONAL: "pays", CONTINENT: "continent", GLOBAL: "monde", OTHER: "autre",
};

/**
 * Territoires de ChangeTheGame (communes, provinces, régions…), lisibles par tous avec la clé publique : aucun jeton.
 * Rien n'est écrit chez CTG.
 */
export async function territoiresCtg(f: typeof fetch = fetch): Promise<Fiche[]> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle) return [];
  const r = await f(`${rest}/territories?is_deleted=eq.false&select=id,name,level&order=name&limit=2000`,
    { headers: { apikey: cle }, signal: AbortSignal.timeout(10000) });
  if (!r.ok) throw new Error(`territoires ${r.status}`);
  return ((await r.json()) as { id?: string; name?: string; level?: string }[])
    .filter((x) => x.id && UUID.test(x.id) && x.name?.trim())
    .map((x) => ({ cible: "ctg_territoire" as const, id: String(x.id), nom: x.name!.trim(), niveau: x.level ?? null }));
}

/** Un territoire de ChangeTheGame par son identifiant (clé publique). */
export async function territoireCtgParId(id: string, f: typeof fetch = fetch): Promise<Fiche | null> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle || !UUID.test(id)) return null;
  const r = await f(`${rest}/territories?id=eq.${id}&is_deleted=eq.false&select=id,name,level&limit=1`,
    { headers: { apikey: cle }, signal: AbortSignal.timeout(8000) });
  if (!r.ok) return null;
  const x = ((await r.json()) as { id?: string; name?: string; level?: string }[])[0];
  return x?.id && x.name ? { cible: "ctg_territoire", id: String(x.id), nom: x.name.trim(), niveau: x.level ?? null } : null;
}

/** Niveaux et granularités du formulaire « Ajouter un territoire » de ChangeTheGame (mêmes valeurs, mêmes libellés). */
export const NIVEAUX_CREATION_TERRITOIRE: [string, string, string][] = [
  ["TOWN", "Commune / ville", "Une commune ou une zone urbaine"],
  ["PROVINCE", "Province / département", "Une division administrative infrarégionale"],
  ["REGION", "Région / État", "Une grande zone infranationale"],
  ["NATIONAL", "Pays", "Un État souverain"],
  ["CONTINENT", "Continent", "Une masse continentale"],
];
export const GRANULARITES_TERRITOIRE: [string, string, string][] = [
  ["DISTRICT_OR_COMMUNE", "District / commune", "Le plus précis — correspond à une commune précise"],
  ["NUTS3", "NUTS3 (niveau arrondissement)", "Unité statistique européenne — ex. arrondissement, Landkreis"],
  ["NUTS2", "NUTS2 (niveau province)", "Unité statistique européenne — ex. province, département"],
  ["NUTS1", "NUTS1 (niveau région)", "Unité statistique européenne — ex. Länder, grandes régions"],
  ["COUNTRY", "Pays", "Frontière nationale"],
  ["CUSTOM_PERIMETER", "Périmètre personnalisé", "Zone définie à la main"],
];

export interface NouveauTerritoire {
  nom: string; niveau: string; granularite: string; description: string | null; latitude: number | null; longitude: number | null;
}

/** Vérifie ce que le formulaire envoie ; null si quelque chose ne va pas. */
export function lireNouveauTerritoire(x: Record<string, unknown>): NouveauTerritoire | null {
  const nom = String(x.nom ?? "").trim().slice(0, 120);
  const niveau = String(x.niveau ?? ""); const granularite = String(x.granularite ?? "");
  if (nom.length < 2 || !NIVEAUX_CREATION_TERRITOIRE.some(([v]) => v === niveau)
      || !GRANULARITES_TERRITOIRE.some(([v]) => v === granularite)) return null;
  const nombre = (v: unknown, max: number) => {
    const n = typeof v === "number" ? v : typeof v === "string" && v.trim() ? Number(v) : NaN;
    return Number.isFinite(n) && Math.abs(n) <= max ? n : null;
  };
  const latitude = nombre(x.latitude, 90); const longitude = nombre(x.longitude, 180);
  const description = String(x.description ?? "").trim().slice(0, 1000) || null;
  return { nom, niveau, granularite, description, latitude: longitude === null ? null : latitude, longitude: latitude === null ? null : longitude };
}

/**
 * Crée le territoire chez ChangeTheGame au nom de la personne (son jeton) : CTG la note comme créatrice (et gardienne
 * du territoire), comme si elle l'avait créé sur ChangeTheGame. Seule écriture du site dans les territoires de CTG.
 */
export async function creerTerritoireCtg(jeton: string, t: NouveauTerritoire, f: typeof fetch = fetch): Promise<Fiche> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle) throw new Error("ChangeTheGame n'est pas configuré");
  const r = await f(`${rest}/territories?select=id,name,level`, {
    method: "POST",
    headers: { apikey: cle, authorization: `Bearer ${jeton}`, "content-type": "application/json", prefer: "return=representation" },
    body: JSON.stringify({ name: t.nom, level: t.niveau, granularity: t.granularite, summary: t.description, latitude: t.latitude, longitude: t.longitude }),
    signal: AbortSignal.timeout(10000),
  });
  if (!r.ok) throw new Error(`création du territoire refusée par ChangeTheGame (${r.status})`);
  const x = ((await r.json()) as { id?: string; name?: string; level?: string }[])[0];
  if (!x?.id || !UUID.test(x.id)) throw new Error("ChangeTheGame n'a pas renvoyé le territoire créé");
  return { cible: "ctg_territoire", id: x.id, nom: String(x.name ?? t.nom), niveau: x.level ?? t.niveau };
}

/**
 * Le nom du lieu tel que le Pilote l'écrit en tête du titre d'une mission (« La Briktrie · collecte (Ottignies) » →
 * « La Briktrie »), ou null si le titre ne commence pas par un nom (pas de séparateur, ou rien qu'une commune).
 */
export function lieuDuTitre(titre: string, commune?: string | null): string | null {
  const tete = titre.split(/\s[·–—|:-]\s|\(/)[0].trim();
  if (!tete || tete === titre.trim() || tete.length < 2 || tete.length > 120) return null;
  if (commune && normaliser(tete) === normaliser(commune)) return null;
  return tete;
}

/** Une guilde ou une organisation de CTG par son identifiant (vérification d'un choix fait dans la recherche). */
export async function ficheCtgParId(cible: "ctg_guild" | "ctg_company", id: string, jeton: string,
  f: typeof fetch = fetch): Promise<Fiche | null> {
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle || !/^[A-Za-z0-9_-]{1,64}$/.test(id)) return null;
  const table = cible === "ctg_guild" ? "guilds" : "companies";
  const r = await f(`${rest}/${table}?id=eq.${encodeURIComponent(id)}&is_deleted=eq.false&select=id,name&limit=1`,
    { headers: { apikey: cle, authorization: `Bearer ${jeton}` }, signal: AbortSignal.timeout(8000) });
  if (!r.ok) return null;
  const x = ((await r.json()) as { id?: string; name?: string }[])[0];
  return x?.id && x.name ? { cible, id: String(x.id), nom: String(x.name) } : null;
}

/** Fiche telle que la recherche de la page la reçoit (lieux et territoires, filtrés dans le navigateur). */
export interface FicheLocale { cible: CandidatEntite["cible"]; id: string; nom: string; detail: string }

/**
 * Lieux (fiches du site, venues de Space2, avec leur guilde ChangeTheGame quand elle existe) et territoires de CTG.
 * Aucun lien vers Space2 lui-même : un lieu s'ouvre sur sa fiche du site (/lieux/<id>).
 */
export async function fichesLocales(): Promise<{ lieux: (Fiche & { guilde: string | null })[]; territoires: Fiche[]; muets: string[] }> {
  const { chargerLieux } = await import("./space2");
  const muets: string[] = [];
  const [l, t] = await Promise.all([
    chargerLieux().then((r) => (r.exemple ? [] : r.lieux)).catch((e) => { console.error("Lieux Space2 :", e); muets.push("lieux"); return []; }),
    territoiresCtg().catch((e) => { console.error("Territoires CTG :", e); muets.push("territoires"); return [] as Fiche[]; }),
  ]);
  const lieux = l.filter((x) => x.space2_id && x.tiers_lieu).map((x) => ({
    cible: "space2_lieu" as const, id: String(x.space2_id), nom: x.tiers_lieu, commune: x.commune ?? null,
    guilde: x.ctg_entity_id && UUID.test(x.ctg_entity_id) ? x.ctg_entity_id : null,
  }));
  return { lieux, territoires: t, muets };
}

export function enFichesLocales(lieux: (Fiche & { guilde?: string | null })[], territoires: Fiche[]): FicheLocale[] {
  return [
    ...lieux.map((l) => ({ cible: l.cible, id: l.id, nom: l.nom, detail: [l.commune, l.guilde ? "guilde ChangeTheGame" : ""].filter(Boolean).join(" · ") })),
    ...territoires.map((t) => ({ cible: t.cible, id: t.id, nom: t.nom, detail: (t.niveau && NIVEAU_TERRITOIRE[t.niveau]) || "" })),
  ];
}

/** Le bloc JSON lu par la recherche (ChercheurFiche), sans « < » qui fermerait la balise. */
export const jsonFichesLocales = (f: FicheLocale[]) => JSON.stringify(f).replace(/</g, "\\u003c");

/**
 * Retrouve la fiche choisie (« <cible>:<id> ») : jamais le nom envoyé par le formulaire. Guildes et organisations CTG
 * sont relues chez CTG par leur identifiant.
 */
export async function ficheChoisie(choix: string, connues: Pick<Fiche, "cible" | "id" | "nom">[], jeton: string | null): Promise<Fiche | null> {
  const [cible, ...reste] = choix.split(":"); const id = reste.join(":");
  if (!id) return null;
  const f = connues.find((c) => c.cible === cible && c.id === id);
  if (f) return { cible: f.cible, id: f.id, nom: f.nom };
  if ((cible === "ctg_guild" || cible === "ctg_company") && jeton) return ficheCtgParId(cible, id, jeton);
  if (cible === "ctg_territoire") return territoireCtgParId(id); // par exemple un territoire tout juste créé
  return null;
}

/** Adresse d'une fiche pour l'afficher : jamais Space2 (un lieu s'ouvre sur le site). */
export function adresseFiche(cible: string | null, id: string | null): string | null {
  if (!cible || !id) return null;
  const ctg = "https://changethegame.xyz";
  if (cible === "space2_lieu") return `/lieux/${encodeURIComponent(id)}`;
  if (cible === "ctg_guild") return `${ctg}/guilds/${encodeURIComponent(id)}`;
  if (cible === "ctg_company") return `${ctg}/companies/${encodeURIComponent(id)}`;
  return null;
}
