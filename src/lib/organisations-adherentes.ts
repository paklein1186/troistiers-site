/**
 * Organisations adhérentes de la guilde (demande de PA du 4/12, page Partenaires) : fonctions publiques de ChangeTheGame
 * guild_member_organisations (liste) et guild_member_organisation (fiche), migration changethegame 20261219090000.
 * Une organisation (ou une guilde qui n'est pas un lieu) dont au moins une personne en règle porte le badge confirmé.
 * Personnes (décision de PA du 4/12) : seules celles dont le profil ChangeTheGame est visible sur les sites publics sont
 * nommées, les autres sont comptées. Lu avec la clé publique (CTG_CLE_PUBLIQUE), gardé 30 minutes.
 * null = inconnu (pas de clé, fonction pas encore en production, CTG injoignable) : jamais « aucune organisation ».
 */
import { env, guildeCtg } from "./ctg";
import { urlRestCtg } from "./prix-ctg";

export interface OrganisationAdherente {
  id: string; ctg: "GUILD" | "COMPANY"; nom: string; logo: string | null; resume: string | null;
  categorie: string | null; couleur: string | null; membres: number;
}
export interface MembreVisible { id: string; nom: string; photo: string | null; accroche: string | null }
export interface FicheOrganisation extends OrganisationAdherente {
  banniere: string | null; description: string | null; mission: string | null; territoire: string | null;
  liens: { site?: string; linkedin?: string; instagram?: string };
  visibles: MembreVisible[]; autres: number;
}

const DUREE = 30 * 60_000;
let cacheListe: { le: number; v: OrganisationAdherente[] | null } | null = null;
const cacheFiches = new Map<string, { le: number; v: FicheOrganisation | null }>();
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Adresse web sûre (https ou http), sinon null : rien d'autre ne part dans un href ou un src. */
export function adresseSure(v: unknown): string | null {
  if (typeof v !== "string" || !v.trim()) return null;
  try {
    const u = new URL(v.trim());
    return u.protocol === "https:" || u.protocol === "http:" ? u.toString() : null;
  } catch { return null; }
}
const texte = (v: unknown): string | null => (typeof v === "string" && v.trim() ? v.trim() : null);
const couleurSure = (v: unknown) => (typeof v === "string" && /^#[0-9a-fA-F]{3,8}$/.test(v) ? v : null);

function versOrganisation(l: Record<string, any>): OrganisationAdherente | null {
  const id = l?.entity_id; const ctg = l?.entity_type; const nom = texte(l?.nom);
  if (typeof id !== "string" || !UUID.test(id) || (ctg !== "GUILD" && ctg !== "COMPANY") || !nom) return null;
  return {
    id, ctg, nom, logo: adresseSure(l.logo_url), resume: texte(l.description ?? l.mission),
    categorie: texte(l.categorie?.nom), couleur: couleurSure(l.categorie?.couleur),
    membres: Number.isInteger(l.membres) ? l.membres : 0,
  };
}

export function versOrganisations(lignes: unknown): OrganisationAdherente[] | null {
  if (!Array.isArray(lignes)) return null;
  return lignes.map(versOrganisation).filter((o): o is OrganisationAdherente => o !== null);
}

export function versFiche(d: unknown): FicheOrganisation | null {
  if (!d || typeof d !== "object") return null;
  const l = d as Record<string, any>;
  const base = versOrganisation({ ...l, description: l.mission ?? l.description, membres: 0 });
  if (!base) return null;
  const visibles: MembreVisible[] = (Array.isArray(l.membres) ? l.membres : []).flatMap((m: any) => {
    const nom = texte(m?.nom);
    return typeof m?.user_id === "string" && UUID.test(m.user_id) && nom
      ? [{ id: m.user_id, nom, photo: adresseSure(m.avatar_url), accroche: texte(m.accroche) }] : [];
  });
  const autres = Number.isInteger(l.autres_membres) && l.autres_membres > 0 ? l.autres_membres : 0;
  const liens: FicheOrganisation["liens"] = {};
  const site = adresseSure(l.site_web); if (site) liens.site = site;
  const linkedin = adresseSure(l.linkedin); if (linkedin) liens.linkedin = linkedin;
  const instagram = adresseSure(l.instagram); if (instagram) liens.instagram = instagram;
  return {
    ...base, membres: visibles.length + autres, banniere: adresseSure(l.banniere_url),
    description: texte(l.description), mission: texte(l.mission), territoire: texte(l.territoire?.nom),
    liens, visibles, autres,
  };
}

async function rpc(nom: string, corps: Record<string, string>, f: typeof fetch): Promise<unknown> {
  const cle = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  if (!cle || !rest) throw new Error("clé publique ou adresse de ChangeTheGame absente");
  const r = await f(`${rest}/rpc/${nom}`, {
    method: "POST",
    headers: { apikey: cle, "content-type": "application/json" },
    body: JSON.stringify(corps),
    signal: AbortSignal.timeout(5000),
  });
  if (!r.ok) throw new Error(`${nom} ${r.status}`);
  return r.json();
}

export async function organisationsAdherentes(f: typeof fetch = fetch, maintenant = Date.now()): Promise<OrganisationAdherente[] | null> {
  if (cacheListe && maintenant - cacheListe.le < DUREE) return cacheListe.v;
  const guilde = guildeCtg();
  if (!UUID.test(guilde) || !env("CTG_CLE_PUBLIQUE")) return null;
  try {
    cacheListe = { le: maintenant, v: versOrganisations(await rpc("guild_member_organisations", { p_guild_id: guilde }, f)) };
    return cacheListe.v;
  } catch (e) {
    console.error("Organisations adhérentes :", e);
    return cacheListe?.v ?? null;
  }
}

/** Fiche d'une organisation adhérente ; null si elle n'est pas (ou plus) adhérente, ou si c'est inconnu. */
export async function ficheOrganisation(id: string, f: typeof fetch = fetch, maintenant = Date.now()): Promise<FicheOrganisation | null> {
  if (!UUID.test(id)) return null;
  const c = cacheFiches.get(id);
  if (c && maintenant - c.le < DUREE) return c.v;
  const guilde = guildeCtg();
  if (!UUID.test(guilde) || !env("CTG_CLE_PUBLIQUE")) return null;
  try {
    const v = versFiche(await rpc("guild_member_organisation", { p_guild_id: guilde, p_entity_id: id }, f));
    if (cacheFiches.size > 500) cacheFiches.clear();
    cacheFiches.set(id, { le: maintenant, v });
    return v;
  } catch (e) {
    console.error("Fiche d'organisation :", e);
    return c?.v ?? null;
  }
}

/** Pour les tests. */
export const viderCacheOrganisations = () => { cacheListe = null; cacheFiches.clear(); };
