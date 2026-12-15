/**
 * Anciennes adresses du site Odoo (www.troistiers.space, plan du site relu le 15/12/2026 : 102 adresses). Le jour où
 * troistiers.space pointe vers ce site, un lien ancien (moteur de recherche, courriel, partage) ne tombe pas sur une
 * erreur : il mène à la page qui a pris la suite (redirection permanente 301).
 * Ce qui reste sur Odoo (événements et inscriptions, lettre d'information) part vers l'adresse d'Odoo (ODOO_URL), si
 * elle est sur un autre domaine que la page demandée ; sinon vers la page du site qui en tient lieu.
 */
const EXACTES: Record<string, string> = {
  "/accueil": "/",
  "/trois-tiers-c-est-quoi": "/trois-tiers",
  "/genesis": "/trois-tiers",
  "/equipe-trois-tiers": "/association",
  "/rejoindre-l-equipe": "/association",
  "/accompagnement": "/accompagner",
  "/structuration": "/accompagner/sur-mesure",
  "/champs-d-intervention": "/accompagner/360",
  "/biosphere": "/accompagner/360#biosphere",
  "/sociosphere": "/accompagner/360#sociosphere",
  "/technosphere": "/accompagner/360#technosphere",
  "/accompagnateur-ice-s": "/accompagner/accompagnants",
  "/cartographie-des-tiers-lieux": "/carte",
  "/capitalisation": "/actualites/capitalisation",
  "/typesdemembres": "/adherer",
  "/contact-1": "/contact",
  "/events": "/agenda",
  "/actu-tiers-lieu-grune": "/actualites",
  "/easter-egg": "/",
  "/terms": "/mentions-legales",
};

/** Préfixes : l'adresse et tout ce qui est en dessous (« /shop » et « /shop/… »). */
const PREFIXES: [string, string][] = [
  ["/shop", "/adherer"], // anciennes cotisations : l'adhésion passe par « Adhérer »
  ["/customers", "/carte"], // annuaire Odoo des lieux
  ["/partners", "/partenaires"],
  ["/blog", "/actualites"],
  ["/profile", "/membre"],
];

/** Restent sur Odoo : événements, inscriptions, lettre d'information ; repli sur le site si Odoo n'a pas d'autre domaine. */
const ODOO: [string, string][] = [
  ["/event", "/agenda"],
  ["/newslettersub", "/agenda"],
];

const sous = (chemin: string, prefixe: string) => chemin === prefixe || chemin.startsWith(prefixe + "/");

/** Adresse vers laquelle rediriger une ancienne adresse d'Odoo, ou null si le chemin n'en est pas une. */
export function nouvelleAdresse(url: URL, adresseOdoo: string): string | null {
  const chemin = url.pathname.length > 1 ? url.pathname.replace(/\/+$/, "") : url.pathname;
  if (EXACTES[chemin]) return EXACTES[chemin];
  for (const [p, cible] of PREFIXES) if (sous(chemin, p)) return cible;
  for (const [p, repli] of ODOO) {
    if (!sous(chemin, p)) continue;
    let odoo: URL | null = null;
    try { odoo = adresseOdoo ? new URL(adresseOdoo) : null; } catch { odoo = null; }
    return odoo && odoo.host !== url.host ? `${odoo.origin}${url.pathname}${url.search}` : repli;
  }
  return null;
}
