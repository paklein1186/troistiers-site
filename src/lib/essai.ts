import { timingSafeEqual, createHash } from "node:crypto";

/**
 * Version d'essai en ligne (décision de PA du 1/12/2026, option A) : le site tourne sur un serveur pour que l'équipe
 * le voie avant la mise en ligne de troistiers.space. Tant que ESSAI_MOT_DE_PASSE est réglé, chaque page demande ce
 * mot de passe partagé (fenêtre du navigateur, n'importe quel nom d'utilisateur) et un bandeau rappelle que c'est un
 * essai. Seule /sante répond sans mot de passe (vérification de l'hébergeur). Mode d'emploi : docs/essai-en-ligne.md.
 */
const brut = (k: string) => process.env[k] ?? (import.meta.env?.[k] as string | undefined);
const motDePasse = () => (brut("ESSAI_MOT_DE_PASSE") ?? "").trim();
export const estEssai = () => motDePasse() !== "";

const empreinte = (s: string) => createHash("sha256").update(s).digest();

/** Vrai si l'en-tête Authorization porte le bon mot de passe (comparaison à temps constant). */
export function accesEssaiAccorde(authorization: string | null, attendu = motDePasse()): boolean {
  if (!attendu) return true;
  const m = /^Basic\s+(.+)$/i.exec(authorization ?? "");
  if (!m) return false;
  let decode = "";
  try { decode = Buffer.from(m[1], "base64").toString("utf8"); } catch { return false; }
  const donne = decode.slice(decode.indexOf(":") + 1);
  return timingSafeEqual(empreinte(donne), empreinte(attendu));
}

export const reponseEssaiRefuse = () =>
  new Response("Version d'essai de troistiers.space : mot de passe demandé (voir le message de l'équipe).", {
    status: 401,
    headers: { "www-authenticate": 'Basic realm="Trois-Tiers, version d\'essai", charset="UTF-8"', "content-type": "text/plain; charset=utf-8", "x-robots-tag": "noindex" },
  });
