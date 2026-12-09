// Carte d'une personne (9/12) : profil public ChangeTheGame + projets visibles par qui regarde. Voir src/lib/personnes-ctg.ts.
import type { APIRoute } from "astro";
import { acteurConnecte } from "../../../lib/acteur";
import { baseConfiguree, profilCtg, projetsVisibles } from "../../../lib/base";
import { chargerContenu } from "../../../lib/contenu";
import { estIdPersonne, nomDansProjets, profilPublicCtg, projetsDePersonne } from "../../../lib/personnes-ctg";

export const prerender = false;

const json = (corps: unknown, status = 200) =>
  new Response(JSON.stringify(corps), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "private, no-store" } });

export const GET: APIRoute = async ({ params, locals, cookies }) => {
  const id = String(params.id ?? "");
  if (!estIdPersonne(id) || !baseConfiguree()) return json({ erreur: "inconnue" }, 404);
  const acteur = locals.utilisateur ? await acteurConnecte(cookies).catch(() => null) : null;
  let liste;
  try { liste = await projetsVisibles(acteur); } catch (e) { console.error("Carte personne :", e); return json({ erreur: "indisponible" }, 503); }
  const projets = projetsDePersonne(liste, id);
  // Personne absente des projets que l'on peut voir : pas de carte (pas d'annuaire des membres).
  if (!projets.length) return json({ erreur: "inconnue" }, 404);
  const profil = await profilPublicCtg(id);
  return json({
    nom: profil?.nom ?? nomDansProjets(liste, id),
    accroche: profil?.accroche ?? null, presentation: profil?.presentation ?? null, photo: profil?.photo ?? null, lieu: profil?.lieu ?? null,
    profil: profilCtg(id, chargerContenu().liens.changethegame_guilde),
    projets: projets.slice(0, 20).map((p) => ({ titre: p.titre, role: p.role, lien: acteur ? `/membre/projets/${p.id}` : `/projets/${p.id}` })),
  });
};
