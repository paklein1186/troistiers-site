/**
 * Quêtes de la guilde Trois-Tiers sur ChangeTheGame (fonction CTG `guild-quests`), lues avec le jeton CTG d'un·e admin :
 * la salle d'attente des Champs y relève les quêtes nées sur ChangeTheGame. La base ne garde que leur identifiant.
 */
import { guildeCtg, urlFonctionsCtg } from "./ctg";

export interface QueteCtg {
  /** Mode « membre » (jeton d'une personne) : full = présentation complète ; teaser = fiche seule + demande d'accès. */
  access?: "full" | "teaser";
  request_access_url?: string;
  id: string; title: string; description: string | null; quest_nature: string | null; status: string | null;
  cover_image_url: string | null; website_url: string | null; web_tags: string[]; url: string; updated_at: string | null;
}

export interface QueteCtgAdmin extends QueteCtg { is_draft: boolean | null; public_visibility: string | null; link: string | null }

/** Quêtes de la guilde, avec le mode reconnu par CTG (admin, member, public) pour expliquer un refus. Laisse passer les erreurs. */
export async function lireQuetesGuilde(jeton: string, f: typeof fetch = fetch, attenteMs = 20000): Promise<{ mode: string; quetes: QueteCtgAdmin[] }> {
  const guilde = encodeURIComponent(guildeCtg());
  const r = await f(`${urlFonctionsCtg()}/guild-quests?guild_id=${guilde}`, {
    headers: { authorization: `Bearer ${jeton}` }, signal: AbortSignal.timeout(attenteMs),
  });
  if (!r.ok) throw new Error(`guild-quests ${r.status}`);
  const d = (await r.json()) as { mode?: string; quests?: QueteCtgAdmin[] };
  return { mode: d.mode ?? "public", quetes: d.quests ?? [] };
}
