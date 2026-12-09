/**
 * Petite carte d'une personne (demande de PA du 9/12) : au clic sur un nom (pilotage, personnes impliquées), qui c'est
 * (profil public de ChangeTheGame : nom, accroche, présentation, photo, lieu), les projets **que la personne qui regarde
 * peut voir** où elle est impliquée, et le lien vers le profil complet sur ChangeTheGame.
 * Le profil vient de la vue publique `profiles_public` de CTG (clé publique, rien n'est écrit chez CTG, rien n'est gardé
 * dans la base : 30 minutes en mémoire). Les projets viennent de la base, selon le gradient de la personne qui regarde :
 * une personne qui n'apparaît dans aucun projet visible n'a pas de carte (on ne sert pas d'annuaire).
 */
import { env } from "./ctg";
import { urlRestCtg } from "./prix-ctg";
import type { ProjetVu } from "./base";

export interface ProfilPublic { nom: string | null; accroche: string | null; presentation: string | null; photo: string | null; lieu: string | null }
export interface ProjetDePersonne { id: string; titre: string; role: string }

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const estIdPersonne = (id: string) => UUID.test(id);
const cache = new Map<string, { le: number; profil: ProfilPublic | null }>();
const DUREE = 30 * 60_000;

const texte = (v: unknown, max: number) => (typeof v === "string" && v.trim() ? v.trim().slice(0, max) : null);
/** Photo : seulement une adresse https (jamais data:, javascript:…). */
const photo = (v: unknown) => { try { const u = new URL(String(v)); return u.protocol === "https:" ? u.href : null; } catch { return null; } };

export function enProfil(x: Record<string, unknown> | undefined): ProfilPublic | null {
  if (!x) return null;
  return { nom: texte(x.name, 120), accroche: texte(x.headline, 200), presentation: texte(x.bio, 1200), photo: photo(x.avatar_url), lieu: texte(x.location, 120) };
}

export async function profilPublicCtg(id: string, f: typeof fetch = fetch): Promise<ProfilPublic | null> {
  if (!estIdPersonne(id)) return null;
  const c = cache.get(id);
  if (c && Date.now() - c.le < DUREE) return c.profil;
  const rest = urlRestCtg(); const cle = env("CTG_CLE_PUBLIQUE");
  if (!rest || !cle) return null;
  try {
    const r = await f(`${rest}/profiles_public?user_id=eq.${id}&select=name,headline,bio,avatar_url,location&limit=1`,
      { headers: { apikey: cle }, signal: AbortSignal.timeout(6000) });
    if (!r.ok) throw new Error(`profil ${r.status}`);
    const profil = enProfil(((await r.json()) as Record<string, unknown>[])[0]);
    cache.set(id, { le: Date.now(), profil });
    return profil;
  } catch (e) {
    console.error("Profil ChangeTheGame :", e);
    return null;
  }
}

/** Projets (déjà filtrés par la base pour la personne qui regarde) où la personne apparaît : pilotage ou impliquée. */
export function projetsDePersonne(projets: Pick<ProjetVu, "id" | "titre" | "lead" | "personnes">[], id: string): ProjetDePersonne[] {
  const out: ProjetDePersonne[] = [];
  for (const p of projets) {
    if (p.lead?.id === id) { out.push({ id: p.id, titre: p.titre, role: "Pilotage" }); continue; }
    const x = (p.personnes ?? []).find((y) => y.id === id);
    if (x) out.push({ id: p.id, titre: p.titre, role: x.role || "Impliqué·e" });
  }
  return out.sort((a, b) => (a.role === "Pilotage" ? 0 : 1) - (b.role === "Pilotage" ? 0 : 1) || a.titre.localeCompare(b.titre, "fr"));
}

/** Nom affiché faute de profil CTG : celui que le projet donne. */
export function nomDansProjets(projets: Pick<ProjetVu, "lead" | "personnes">[], id: string): string | null {
  for (const p of projets) {
    if (p.lead?.id === id && p.lead.nom) return p.lead.nom;
    const x = (p.personnes ?? []).find((y) => y.id === id);
    if (x?.nom) return x.nom;
  }
  return null;
}
