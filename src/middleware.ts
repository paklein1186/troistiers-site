import { defineMiddleware } from "astro:middleware";
import { lireSession } from "./lib/session";
import { oublierCompteurs } from "./lib/compteurs-coordination";
import { demarrerSynchroPilote } from "./lib/synchro-pilote";
import { demarrerRappelsAValider } from "./lib/publication-ctg";
import { verifierBacASable } from "./lib/bac-a-sable";
import { prechaufferSpace2 } from "./lib/space2";
import { chargerContenu } from "./lib/contenu";
import { accesEssaiAccorde, reponseEssaiRefuse } from "./lib/essai";
import { dictionnaireAnglais, lienVersAnglais, traduireHtml } from "./lib/traduction";
import { compresser } from "./lib/compression";
import { nouvelleAdresse } from "./lib/anciennes-adresses";
import { adresseOdoo } from "./lib/odoo";
import { aVersionAnglaise, cheminDeMd, estPagePublique, indexationOuverte, pageEnMarkdown } from "./lib/ia";

// Bac à sable : refuse une base de production, coupe ce qui toucherait des données réelles (avant tout démarrage).
const coupes = verifierBacASable();
if (coupes.length) console.log(`Bac à sable : réglages neutralisés (${coupes.join(", ")}).`);

// Synchronisation automatique du Pilote 3/3 depuis son fichier d'export (si PILOTE_33_EXPORT est réglé).
demarrerSynchroPilote();
// Rappels du lundi (3B) : notification ChangeTheGame aux référent·es qui ont des nouveautés du Pilote à valider.
demarrerRappelsAValider();
// Carte et observatoire prêts d'avance : Space2 est lu en arrière-plan, jamais pendant qu'un visiteur attend.
prechaufferSpace2(chargerContenu().carte?.pays ?? ["Belgique"]);

// Chaque requête connaît la personne connectée (ou null) avant d'arriver aux pages.
// « /page.md » : la page publique, vue par un visiteur anonyme, convertie en Markdown (convention llms.txt, src/lib/ia.ts).
// Tant que l'indexation n'est pas ouverte (INDEXATION_OUVERTE), chaque réponse demande aux robots de ne pas indexer.
export const onRequest = defineMiddleware(async (ctx, next) => compresser(ctx.request, await traiter(ctx, next)));

async function traiter(ctx: Parameters<Parameters<typeof defineMiddleware>[0]>[0], next: Parameters<Parameters<typeof defineMiddleware>[0]>[1]): Promise<Response> {
  // Un formulaire envoyé dans l'espace membre peut changer ce qui attend la coordination (menu latéral).
  if (ctx.request.method === "POST" && ctx.url.pathname.startsWith("/membre")) oublierCompteurs();
  // Version d'essai en ligne : mot de passe partagé sur tout le site (src/lib/essai.ts), sauf /sante.
  if (ctx.url.pathname !== "/sante" && !accesEssaiAccorde(ctx.request.headers.get("authorization"))) return reponseEssaiRefuse();
  // Anciennes adresses du site Odoo : redirection permanente vers la page qui a pris la suite.
  if (ctx.request.method === "GET" || ctx.request.method === "HEAD") {
    const cible = nouvelleAdresse(ctx.url, adresseOdoo());
    if (cible) return new Response(null, { status: 301, headers: { location: cible } });
  }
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
  // « /en/page » : la page publique en anglais (page française rendue puis traduite, src/lib/traduction.ts).
  const en = /^\/en(\/.*)?$/.exec(ctx.url.pathname);
  if (en) {
    const fr = (en[1] ?? "/").replace(/(.)\/+$/, "$1") || "/";
    if (!aVersionAnglaise(fr)) return Response.redirect(new URL(fr + ctx.url.search, ctx.url), 302);
    ctx.locals.utilisateur = lireSession(ctx.cookies);
    ctx.locals.langue = "en";
    // Un formulaire envoyé depuis la version anglaise est traité par la page française, et la réponse reste en anglais
    // (erreurs traduites ; le retour « message envoyé » revient sur /en/…).
    const r = await next(fr + ctx.url.search);
    const suite = r.headers.get("location");
    if (suite && r.status >= 300 && r.status < 400) {
      const entetesSuite = new Headers(r.headers);
      entetesSuite.set("location", lienVersAnglais(suite, aVersionAnglaise));
      return new Response(null, { status: r.status, headers: entetesSuite });
    }
    if (!(r.headers.get("content-type") ?? "").includes("text/html")) return r;
    const html = traduireHtml(await r.text(), dictionnaireAnglais(), (href) => lienVersAnglais(href, aVersionAnglaise));
    const entetes = new Headers(r.headers);
    entetes.delete("content-length");
    entetes.set("content-language", "en");
    if (!indexationOuverte()) entetes.set("x-robots-tag", "noindex");
    return new Response(html, { status: r.status, headers: entetes });
  }
  ctx.locals.utilisateur = lireSession(ctx.cookies);
  const r = await next();
  if (!indexationOuverte()) r.headers.set("x-robots-tag", "noindex");
  return r;
}
