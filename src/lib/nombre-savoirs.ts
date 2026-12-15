import { chargerSavoirs } from "./savoirs";
import { chargerTiersATiers } from "./accompagnement";
import { comActive } from "./actualites";
import { fichesCapitalisation } from "./base";

/**
 * Nombre de savoirs affiché au public (demande de PA du 15/12) : articles repris de l'ancien site, comptes rendus Tiers à
 * Tiers, et fiches de capitalisation partagées par le Pilote (lues dans la base, donc à jour dès qu'on capitalise).
 * La base est facultative : si elle ne répond pas en 3 secondes, on compte sans les fiches.
 */
export async function nombreSavoirs(lireFiches: () => Promise<unknown[]> = fichesCapitalisation, actif = comActive()): Promise<{ total: number; fiches: number }> {
  const fixes = chargerSavoirs().articles.length + chargerTiersATiers().rencontres.filter((r) => r.article).length;
  let fiches = 0;
  if (actif) {
    try {
      fiches = (await Promise.race([
        lireFiches(),
        new Promise<never>((_, non) => setTimeout(() => non(new Error("lent")), 3000)),
      ])).length;
    } catch { /* chiffre facultatif */ }
  }
  return { total: fixes + fiches, fiches };
}
