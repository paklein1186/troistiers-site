import { defineMiddleware } from "astro:middleware";
import { lireSession } from "./lib/session";
import { demarrerSynchroPilote } from "./lib/synchro-pilote";
import { demarrerSynchroQuetes } from "./lib/publication-ctg";
import { verifierBacASable } from "./lib/bac-a-sable";
import { prechaufferSpace2 } from "./lib/space2";
import { chargerContenu } from "./lib/contenu";
import { accesEssaiAccorde, reponseEssaiRefuse } from "./lib/essai";
import { cheminDeMd, estPagePublique, indexationOuverte, pageEnMarkdown } from "./lib/ia";

// Bac à sable : refuse une base de production, coupe ce qui toucherait des données réelles (avant tout démarrage).
const coupes = verifierBacASable();
if (coupes.length) console.log(`Bac à sable : réglages neutralisés (${coupes.join(", ")}).`);

// Synchronisation automatique du Pilote 3/3 depuis son fichier d'export (si PILOTE_33_EXPORT est réglé).
demarrerSynchroPilote();
// Mises à jour des quêtes publiées automatiquement (si CTG_PUBLICATION_AUTO est ouvert).
demarrerSynchroQuetes();
// Carte et observatoire prêts d'avance : Space2 est lu en arrière-plan, jamais pendant qu'un visiteur attend.
prechaufferSpace2(chargerContenu().carte?.pays ?? ["Belgique"]);

// Chaque requête connaît la personne connectée (ou null) avant d'arriver aux pages.
// « /page.md » : la page publique, vue par un visiteur anonyme, convertie en Markdown (convention llms.txt, src/lib/ia.ts).
// Tant que l'indexation n'est pas ouverte (INDEXATION_OUVERTE), chaque réponse demande aux robots de ne pas indexer.
export const onRequest = defineMiddleware(async (ctx, next) => {
  // Version d'essai en ligne : mot de passe partagé sur tout le site (src/lib/essai.ts), sauf /sante.
  if (ctx.url.pathname !== "/sante" && !accesEssaiAccorde(ctx.request.headers.get("authorization"))) return reponseEssaiRefuse();
  const md = ctx.request.method === "GET" ? cheminDeMd(ctx.url.pathname) : null;
  if (md !== null) {
    if (!estPagePublique(md)) return new Response("Pas de version Markdown pour cette adresse.", { status: 404 });
    ctx.locals.utilisateur = null; // toujours la vue publique
    const r = await next(md);
    if (!r.ok || !(r.headers.get("content-type") ?? "").includes("text/html")) return new Response("Page introuvable.", { status: 404 });
    const { markdown } = pageEnMarkdown(await r.text(), md);
    const entetes: Record<string, string> = { "content-type": "text/markdown; charset=utf-8", "cache-control": "public, max-age=900" };
    if (!indexationOuverte()) entetes["x-robots-tag"] = "noindex";
    return new Response(markdown, { headers: entetes });
  }
  ctx.locals.utilisateur = lireSession(ctx.cookies);
  const r = await next();
  if (!indexationOuverte()) r.headers.set("x-robots-tag", "noindex");
  return r;
});
