/**
 * Espace coordination (demande de PA du 8/12) : réservé au badge « Coordination » de la base Trois-Tiers (niveau 5),
 * le même qui décide déjà qui peut trancher dans les files. Ce badge vient de ChangeTheGame (décision de PA du 8/12) :
 * être admin de la guilde Trois-Tiers sur CTG le donne, à chaque lecture du profil (migration 20261209160000).
 * Réponse gardée une minute par personne ; la lecture n'attend jamais plus d'une seconde et demie.
 *
 * Repli (`repli`, en pratique badge equipe ou administrateur de ChangeTheGame) : tant que la fonction n'existe pas dans
 * la base (migration 20261209140000 pas encore appliquée), ou si la base ne répond pas à temps. Les pages de la
 * coordination gardent de toute façon leurs propres vérifications : la base dit non à qui n'a pas le badge.
 */
import { baseConfiguree, rpc } from "./base";

const DUREE_MS = 60_000;
const cache = new Map<string, { quand: number; valeur: boolean }>();

export async function estCoordination(acteur: string | null | undefined, repli: boolean,
  lire: (acteur: string) => Promise<boolean> = (a) => rpc<boolean>("est_coordination", { p_acteur: a }),
  attenteMs = 1500): Promise<boolean> {
  if (!acteur || !baseConfiguree()) return repli;
  const c = cache.get(acteur);
  if (c && Date.now() - c.quand < DUREE_MS) return c.valeur;
  let minuterie: ReturnType<typeof setTimeout> | undefined;
  const delai = new Promise<"delai">((ok) => { minuterie = setTimeout(() => ok("delai"), attenteMs); });
  try {
    const r = await Promise.race([lire(acteur), delai]);
    if (r === "delai") return repli;
    cache.set(acteur, { quand: Date.now(), valeur: r === true });
    if (cache.size > 200) for (const [k, v] of cache) if (Date.now() - v.quand >= DUREE_MS) cache.delete(k);
    return r === true;
  } catch (e) {
    // Fonction absente (PGRST202) : migration pas encore appliquée ; autre erreur : on retombe sur le repli.
    if ((e as { code?: string })?.code !== "PGRST202") console.error("Espace coordination :", e);
    return repli;
  } finally {
    clearTimeout(minuterie);
  }
}

/** Oublie les réponses gardées (tests). */
export const oublierCoordination = () => cache.clear();
