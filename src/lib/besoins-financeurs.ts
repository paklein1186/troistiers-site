/**
 * Besoins des lieux pour les partenaires financiers (demande de PA du 10/12) : une page distincte de « Lieux à
 * soutenir », réservée au badge Partenaire financier (et à l'équipe). Pour chaque lieu adhérent (liste lue chez
 * ChangeTheGame, sinon la sélection Space2) : les besoins mis en avant dans son entretien Space2, et les besoins
 * ouverts des quêtes de sa guilde sur ChangeTheGame (quest_needs, lus avec la clé publique : la base de CTG ne rend
 * que ceux qu'un visiteur peut voir). Rien n'est copié dans la base du site.
 */
import { env } from "./ctg";
import { urlRestCtg } from "./prix-ctg";
import { appCtg } from "./rejoindre";
import { chargerLieux, idLieu, lieuxASoutenir, type Lieu } from "./space2";
import { lieuxAdherents } from "./lieux-adherents";
import { cle } from "./appartenances";

export interface BesoinCtg { titre: string; description: string | null; categorie: string | null; quete: string; lien: string }
export interface BesoinsDuLieu {
  nom: string; territoire: string | null; fiche: string | null; guilde: string | null;
  space2: string[]; ctg: BesoinCtg[];
}

/** Besoins ouverts des quêtes des guildes données, groupés par guilde. */
// publicSeulement : pages publiques du site, seulement les besoins des quêtes que ChangeTheGame montre sur les sites publics
// (public_visibility = public). La clé publique lit aussi ceux des quêtes « private » (constaté le 14/12) : jamais au public.
export async function besoinsCtgParGuilde(guildes: string[], f: typeof fetch = fetch, publicSeulement = false): Promise<Map<string, BesoinCtg[]>> {
  const sortie = new Map<string, BesoinCtg[]>();
  const ids = guildes.filter((g) => /^[0-9a-f-]{36}$/i.test(g));
  const cle_ = env("CTG_CLE_PUBLIQUE");
  const rest = urlRestCtg();
  if (!ids.length || !cle_ || !rest) return sortie;
  const q = new URLSearchParams({
    select: "title,description,category,status,quest_id,quests!inner(title,guild_id,is_draft)",
    status: "eq.OPEN", "quests.guild_id": `in.(${ids.join(",")})`, "quests.is_draft": "eq.false", limit: "500",
  });
  if (publicSeulement) q.set("quests.public_visibility", "eq.public");
  const r = await f(`${rest}/quest_needs?${q}`, { headers: { apikey: cle_ }, signal: AbortSignal.timeout(5000) });
  if (!r.ok) throw new Error(`besoins CTG ${r.status}`);
  for (const n of (await r.json()) as Record<string, any>[]) {
    const g = n?.quests?.guild_id;
    if (typeof g !== "string" || typeof n.title !== "string") continue;
    const liste = sortie.get(g) ?? [];
    liste.push({
      titre: n.title.trim().slice(0, 300), description: typeof n.description === "string" ? n.description.trim().slice(0, 600) || null : null,
      categorie: typeof n.category === "string" && n.category !== "GENERAL" ? n.category : null,
      quete: typeof n.quests.title === "string" ? n.quests.title : "Quête", lien: `${appCtg()}/quests/${encodeURIComponent(n.quest_id)}`,
    });
    sortie.set(g, liste);
  }
  return sortie;
}

const besoinsSpace2 = (l: Lieu) => (l.besoins_mis_en_avant ?? []).map((b) => String(b).trim()).filter(Boolean).slice(0, 12);

/** Assemble la liste : lieux adhérents (CTG) rapprochés de leur fiche Space2 par le nom ou l'identifiant de guilde. */
export async function besoinsDesLieuxAdherents(): Promise<{ lieux: BesoinsDuLieu[]; exemple: boolean; adherentsConnus: boolean }> {
  const [adherents, s2] = await Promise.all([lieuxAdherents(), chargerLieux().catch(() => ({ lieux: [] as Lieu[], exemple: false }))]);
  const fiches = s2.exemple ? [] : s2.lieux;
  const parGuilde = new Map(fiches.filter((l) => l.ctg_entity_id).map((l) => [String(l.ctg_entity_id), l]));
  const parNom = new Map(fiches.map((l) => [cle(l.tiers_lieu), l]));
  let lieux: BesoinsDuLieu[];
  if (adherents) {
    lieux = adherents.map((a) => {
      const l = parGuilde.get(a.id) ?? parNom.get(cle(a.nom));
      return { nom: a.nom, territoire: a.territoire ?? l?.commune ?? null, fiche: l ? `/lieux/${idLieu(l)}` : null, guilde: a.id, space2: l ? besoinsSpace2(l) : [], ctg: [] };
    });
  } else {
    lieux = lieuxASoutenir(fiches).map((l) => ({
      nom: l.tiers_lieu, territoire: l.commune ?? null, fiche: `/lieux/${idLieu(l)}`, guilde: l.ctg_entity_id ? String(l.ctg_entity_id) : null,
      space2: besoinsSpace2(l), ctg: [],
    }));
  }
  try {
    const ctg = await besoinsCtgParGuilde(lieux.map((l) => l.guilde).filter((g): g is string => !!g));
    for (const l of lieux) if (l.guilde) l.ctg = ctg.get(l.guilde) ?? [];
  } catch (e) {
    console.error("Besoins des lieux (ChangeTheGame) :", e);
  }
  lieux.sort((a, b) => (b.space2.length + b.ctg.length) - (a.space2.length + a.ctg.length) || a.nom.localeCompare(b.nom, "fr"));
  return { lieux, exemple: s2.exemple, adherentsConnus: adherents !== null };
}
