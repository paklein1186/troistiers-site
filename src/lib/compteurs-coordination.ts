import { brouillonsAValider, maRevue, nbChamps, nbDemandesRejoindre, nbEvolutionsAValider, nbMessagesNouveaux } from "./base";

/**
 * Ce qui attend la coordination, compté une seule fois pour la page Coordination et pour le menu latéral (demande de
 * PA du 4/12 : le nombre à traiter à côté de chaque file). La base Trois-Tiers est lente par moments : le menu garde les
 * compteurs une minute par personne et n'attend jamais plus d'une seconde et demie ; faute de réponse, il s'affiche
 * sans nombre et les compteurs arrivent à la page suivante.
 */
export interface CompteursCoordination {
  messages: number;
  champs: number;
  revue: number;
  brouillons: number;
  demandes: number;
  evolutions: number;
}

/** Adresse de chaque file dans le menu → clé du compteur. */
export const FILES_COORDINATION: Record<string, keyof CompteursCoordination> = {
  "/membre/coordination/messages": "messages",
  "/membre/coordination/champs": "champs",
  "/membre/revue": "revue",
  "/membre/projets/brouillons": "brouillons",
  "/membre/coordination/demandes": "demandes",
  "/membre/coordination/a-valider": "evolutions",
};

const DUREE_MS = 60_000;
const cache = new Map<string, { quand: number; valeur: Promise<CompteursCoordination> }>();

function compter(acteur: string): Promise<CompteursCoordination> {
  // Une file en erreur compte 0 : les autres s'affichent quand même.
  const zero = (p: Promise<number>) => p.catch((e) => { console.error("Compteurs de la coordination :", e); return 0; });
  return Promise.all([
    zero(nbMessagesNouveaux(acteur)),
    zero(nbChamps(acteur)),
    zero(maRevue(acteur).then((l) => l.length)),
    zero(brouillonsAValider(acteur).then((l) => l.length)),
    zero(nbDemandesRejoindre(acteur)),
    zero(nbEvolutionsAValider(acteur)),
  ]).then(([messages, champs, revue, brouillons, demandes, evolutions]) => ({ messages, champs, revue, brouillons, demandes, evolutions }));
}

/** Compteurs frais (page Coordination, pages des files) ; ils remplacent ceux du cache. */
export function compteursFrais(acteur: string): Promise<CompteursCoordination> {
  const valeur = compter(acteur);
  cache.set(acteur, { quand: Date.now(), valeur });
  return valeur;
}

/**
 * Compteurs pour le menu : ceux de la dernière minute (sauf `frais`, sur les pages de la coordination, où une décision
 * vient peut-être de les changer), sinon une lecture qui n'attend pas plus de `attenteMs`.
 */
export async function compteursMenu(acteur: string, { frais = false, attenteMs = 1500 } = {}): Promise<CompteursCoordination | null> {
  const c = cache.get(acteur);
  // Sur une page de la coordination, la page vient souvent de les relire elle-même : quelques secondes suffisent.
  const valeur = c && Date.now() - c.quand < (frais ? 5_000 : DUREE_MS) ? c.valeur : compteursFrais(acteur);
  if (cache.size > 200) for (const [k, v] of cache) if (Date.now() - v.quand >= DUREE_MS) cache.delete(k);
  let minuterie: ReturnType<typeof setTimeout> | undefined;
  const delai = new Promise<null>((ok) => { minuterie = setTimeout(() => ok(null), attenteMs); });
  try {
    return await Promise.race([valeur, delai]);
  } finally {
    clearTimeout(minuterie);
  }
}

/** Oublie tous les compteurs : une décision (formulaire envoyé dans l'espace membre) peut les avoir changés. */
export const oublierCompteurs = () => cache.clear();
