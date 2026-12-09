/** Fiches publiques (pages dynamiques) annoncées aux IA et dans le plan du site : vues par un visiteur anonyme. */
import { chargerTiersATiers } from "./accompagnement";
import { ancetres, chargerSavoirs } from "./savoirs";
import { comActive } from "./actualites";
import { baseConfiguree, communicationsVisibles, projetsVisibles } from "./base";
import { enVitrine } from "./projets-publics";
import { listeOdoo } from "./odoo";
import { chargerLieux, idLieu, space2Configure } from "./space2";

export interface FichePublique { titre: string; chemin: string; description?: string; groupe: string }

let cache: { quand: number; fiches: FichePublique[] } | null = null;

export async function fichesPubliques(maintenant = Date.now()): Promise<FichePublique[]> {
  if (cache && maintenant - cache.quand < 30 * 60_000) return cache.fiches;
  const fiches: FichePublique[] = [];
  for (const r of chargerTiersATiers().rencontres.filter((x) => x.article)) {
    fiches.push({ titre: r.titre, chemin: `/tiers-a-tiers/${r.id}`, description: r.resume, groupe: "Articles Tiers à Tiers" });
  }
  const savoirs = chargerSavoirs();
  for (const s of savoirs.articles.filter((x) => !x.tiers_a_tiers && !x.a_venir)) { // les Tiers à Tiers sont déjà listés au-dessus
    fiches.push({ titre: s.titre, chemin: `/savoirs/${s.id}`, description: s.resume, groupe: `Savoirs · ${ancetres(savoirs, s.id)[0]?.titre ?? s.titre}` });
  }
  const essais = await Promise.allSettled([
    comActive() ? communicationsVisibles(null, 50) : Promise.resolve([]),
    baseConfiguree() ? projetsVisibles(null) : Promise.resolve([]),
    space2Configure() ? chargerLieux() : Promise.resolve({ lieux: [], exemple: true }),
    Promise.all([listeOdoo("a-venir"), listeOdoo("passes")]),
  ]);
  const [com, projets, lieux, evenements] = essais;
  if (com.status === "fulfilled") for (const c of com.value) fiches.push({ titre: c.titre, chemin: `/actualites/${encodeURIComponent(c.ref)}`, description: c.resume ?? undefined, groupe: "Nouvelles du réseau" });
  if (projets.status === "fulfilled") for (const p of projets.value.filter(enVitrine)) { // la base ne renvoie à un anonyme que ce qui est public (N0)
    fiches.push({ titre: p.titre, chemin: `/projets/${p.id}`, description: p.resume ?? p.phrase ?? undefined, groupe: "Projets" });
  }
  if (lieux.status === "fulfilled" && !lieux.value.exemple) for (const l of lieux.value.lieux) {
    fiches.push({ titre: l.tiers_lieu, chemin: `/lieux/${idLieu(l)}`, description: [l.commune, l.region].filter(Boolean).join(", ") || undefined, groupe: "Lieux du réseau" });
  }
  if (evenements.status === "fulfilled") { // événements relus sur Odoo (src/lib/odoo.ts) : à venir puis passés
    const [avenir, passes] = evenements.value;
    for (const [liste, groupe] of [[avenir, "Événements à venir"], [passes, "Événements passés"]] as const) {
      for (const e of liste.evenements) fiches.push({ titre: e.titre, chemin: `/agenda/${e.slug}`, description: [e.debut.slice(0, 10), e.ville, e.resume].filter(Boolean).join(" · "), groupe });
    }
  }
  for (const e of essais) if (e.status === "rejected") console.error("IA (fiches publiques) :", e.reason);
  cache = { quand: maintenant, fiches };
  return fiches;
}
