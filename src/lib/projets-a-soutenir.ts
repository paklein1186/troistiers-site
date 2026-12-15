/**
 * « À soutenir », partie « Projets et groupes de travail » (décisions de PA du 15/12 : 1B, 2A).
 * Avant ChangeTheGame : les besoins que le ou la référent·e a rendus publics sur la fiche du projet (base Trois-Tiers,
 * projets_a_soutenir, qui applique le gradient). Une fois le projet devenu quête : les besoins ouverts de la quête, lus
 * chez ChangeTheGame, seulement si la quête est montrée sur les sites publics. Rien n'est copié.
 */
import { baseConfiguree, rpc, TYPES_PROJET, type TypeChantier } from "./base";
import { env } from "./ctg";
import { urlRestCtg } from "./prix-ctg";
import { appCtg } from "./rejoindre";
import type { BesoinAffiche } from "./besoins-croises";

interface LigneBase {
  id: string; titre: string | null; resume: string | null; type: TypeChantier | null; quete: string | null;
  besoins: { titre: string; description: string | null; categorie: string }[];
}
export interface ProjetASoutenir {
  id: string; titre: string | null; resume: string | null; type: string; lien: string | null; besoins: BesoinAffiche[];
}

const ID = /^[0-9a-f-]{36}$/i;

/** Besoins ouverts des quêtes publiques données, par quête. */
export async function besoinsDesQuetesPubliques(quetes: string[], f: typeof fetch = fetch): Promise<Map<string, BesoinAffiche[]>> {
  const sortie = new Map<string, BesoinAffiche[]>();
  const ids = [...new Set(quetes.filter((q) => ID.test(q)))];
  const cle = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  if (!ids.length || !cle || !rest) return sortie;
  const q = new URLSearchParams({
    select: "title,quest_id,quests!inner(title,is_draft,public_visibility)", status: "eq.OPEN", quest_id: `in.(${ids.join(",")})`,
    "quests.is_draft": "eq.false", "quests.public_visibility": "eq.public", limit: "500",
  });
  const r = await f(`${rest}/quest_needs?${q}`, { headers: { apikey: cle }, signal: AbortSignal.timeout(5000) });
  if (!r.ok) throw new Error(`besoins des quêtes ${r.status}`);
  for (const n of (await r.json()) as Record<string, any>[]) {
    if (typeof n?.quest_id !== "string" || typeof n.title !== "string" || !n.title.trim()) continue;
    const liste = sortie.get(n.quest_id) ?? [];
    liste.push({ texte: n.title.trim().slice(0, 300), source: "ctg", lien: `${appCtg()}/quests/${encodeURIComponent(n.quest_id)}`,
      quete: typeof n.quests?.title === "string" ? n.quests.title : null });
    sortie.set(n.quest_id, liste);
  }
  return sortie;
}

/** Assemble la liste à partir des lignes de la base et des besoins des quêtes (séparé pour les tests). */
export function assembler(lignes: LigneBase[], quetes: Map<string, BesoinAffiche[]>): ProjetASoutenir[] {
  return lignes.map((l) => ({
    id: l.id, titre: l.titre, resume: l.resume,
    type: (l.type && TYPES_PROJET[l.type]) || "Projet",
    lien: l.titre ? `/projets/${l.id}` : null,
    besoins: l.quete
      ? quetes.get(l.quete) ?? []
      : l.besoins.map((b) => ({ texte: b.titre, source: "projet" as const, lien: null, quete: null })),
  })).filter((p) => p.besoins.length > 0);
}

export async function projetsASoutenir(f: typeof fetch = fetch): Promise<ProjetASoutenir[]> {
  if (!baseConfiguree()) return [];
  const lignes = (await rpc<LigneBase[]>("projets_a_soutenir", {}, f)) ?? [];
  let quetes = new Map<string, BesoinAffiche[]>();
  try {
    quetes = await besoinsDesQuetesPubliques(lignes.map((l) => l.quete).filter((q): q is string => !!q), f);
  } catch (e) {
    console.error("À soutenir (besoins des quêtes) :", e);
  }
  return assembler(lignes, quetes);
}
