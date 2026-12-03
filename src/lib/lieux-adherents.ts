/**
 * Lieux adhérents de la guilde, lus chez ChangeTheGame (Handbook du 3/12, option A de PA) : fonction publique
 * guild_member_places (changethegame, migration 20261214090000). Seulement les fiches de lieu dont un membre en règle
 * porte le badge d'appartenance confirmé ; ni personne ni siège. Lue avec la clé publique (CTG_CLE_PUBLIQUE), gardée
 * 30 minutes. null = inconnu (pas de clé, fonction pas encore en production, CTG injoignable) : jamais « aucun lieu ».
 */
import { env, guildeCtg } from "./ctg";
import { urlRestCtg } from "./prix-ctg";

export interface LieuAdherent { id: string; nom: string; territoire: string | null; couleur: string | null }

let cache: { le: number; lieux: LieuAdherent[] | null } | null = null;
const DUREE = 30 * 60_000;

export function versLieux(lignes: unknown): LieuAdherent[] | null {
  if (!Array.isArray(lignes)) return null;
  const lieux: LieuAdherent[] = [];
  for (const l of lignes as Record<string, any>[]) {
    if (l?.entity_type !== "GUILD" || typeof l.entity_id !== "string" || typeof l.nom !== "string" || !l.nom.trim()) continue;
    const couleur = typeof l.categorie?.couleur === "string" && /^#[0-9a-fA-F]{3,8}$/.test(l.categorie.couleur) ? l.categorie.couleur : null;
    lieux.push({ id: l.entity_id, nom: l.nom.trim(), territoire: typeof l.territoire?.nom === "string" ? l.territoire.nom : null, couleur });
  }
  return lieux;
}

export async function lieuxAdherents(f: typeof fetch = fetch, maintenant = Date.now()): Promise<LieuAdherent[] | null> {
  if (cache && maintenant - cache.le < DUREE) return cache.lieux;
  const cle = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  const guilde = guildeCtg();
  if (!cle || !rest || !/^[0-9a-f-]{36}$/i.test(guilde)) return null;
  try {
    const r = await f(`${rest}/rpc/guild_member_places`, {
      method: "POST",
      headers: { apikey: cle, "content-type": "application/json" },
      body: JSON.stringify({ p_guild_id: guilde }),
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) throw new Error(`lieux adhérents ${r.status}`);
    cache = { le: maintenant, lieux: versLieux(await r.json()) };
    return cache.lieux;
  } catch (e) {
    console.error("Lieux adhérents :", e);
    return cache?.lieux ?? null;
  }
}

/** Pour les tests. */
export const viderCacheLieux = () => { cache = null; };
