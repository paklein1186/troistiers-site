/**
 * Reprise des cotisations payées sur l'ancien système (Odoo), option C de PA du 10/12/2026.
 * La liste Odoo vit dans la base (cotisations_odoo, coordination seule) ; ce module rapproche une demande
 * « J'ai déjà cotisé » des lignes qui lui ressemblent. Il ne décide rien : la coordination valide, puis donne
 * l'adhésion ou les sièges sur ChangeTheGame.
 */
export interface CotisationOdoo {
  reference: string; client: string; montant: number | null; plan: string | null; statut: string | null;
  debut: string | null; prochaine_facture: string | null; fin: string | null;
  repris_le: string | null; repris_message: string | null;
}
export interface Rapprochement { cotisation: CotisationOdoo; score: number; raisons: string[] }

const MOTS_VIDES = new Set(["asbl", "srl", "sprl", "sa", "scrl", "sc", "de", "du", "des", "la", "le", "les", "l", "d", "et", "a", "au", "aux", "en"]);

/** Mots significatifs d'un nom : minuscules, sans accents ni ponctuation, sans mots vides. */
export function mots(texte: string | null | undefined): string[] {
  return (texte ?? "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase()
    .split(/[^a-z0-9]+/).filter((m) => m.length > 1 && !MOTS_VIDES.has(m));
}

/** Part des mots de `a` présents dans `b` (0 à 1). */
function couverture(a: string[], b: string[]): number {
  if (!a.length) return 0;
  const ens = new Set(b);
  return a.filter((m) => ens.has(m)).length / a.length;
}

/** Odoo écrit « Structure, personne » ou « Personne » : on sépare les deux. */
export function lireClient(client: string): { structure: string | null; personne: string } {
  const i = client.lastIndexOf(",");
  return i < 0 ? { structure: null, personne: client.trim() } : { structure: client.slice(0, i).trim(), personne: client.slice(i + 1).trim() };
}

/** Lignes Odoo qui ressemblent à la demande, de la plus probable à la moins probable (score ≥ 0,5). */
export function rapprocher(
  demande: { nom: string; champs: Record<string, string> },
  liste: CotisationOdoo[],
): Rapprochement[] {
  const ref = (demande.champs.reference ?? "").trim().toUpperCase();
  const noms = [demande.nom, demande.champs.payeur].map(mots).filter((m) => m.length);
  const structure = mots(demande.champs.structure);
  const sortie: Rapprochement[] = [];
  for (const c of liste) {
    const raisons: string[] = [];
    let score = 0;
    if (ref && c.reference.toUpperCase() === ref) { score = 1; raisons.push("même référence"); }
    const { structure: cs, personne: cp } = lireClient(c.client);
    const motsClient = mots(c.client);
    const parNom = Math.max(0, ...noms.map((n) => Math.min(couverture(n, mots(cp)), couverture(mots(cp), n))));
    if (parNom >= 0.99) { score = Math.max(score, 0.9); raisons.push("même nom"); }
    else if (parNom >= 0.5) { score = Math.max(score, 0.6); raisons.push("nom proche"); }
    if (structure.length) {
      const parStructure = cs ? couverture(structure, mots(cs)) : couverture(structure, motsClient);
      if (parStructure >= 0.99) { score = Math.max(score, 0.9); raisons.push("même structure"); }
      else if (parStructure >= 0.5) { score = Math.max(score, 0.6); raisons.push("structure proche"); }
    }
    if (raisons.length > 1) score = Math.min(1, score + 0.1);
    if (score >= 0.5) sortie.push({ cotisation: c, score, raisons });
  }
  return sortie.sort((a, b) => b.score - a.score);
}

/** Montant par an (un plan mensuel est multiplié par 12). */
export function montantAnnuel(c: CotisationOdoo): number | null {
  if (c.montant === null) return null;
  return /mensuel|mois|month/i.test(c.plan ?? "") ? c.montant * 12 : c.montant;
}

/**
 * Sièges couverts, selon la règle de l'ancien système (PA, 10/12) : 100 € pour la première personne, 50 € par personne
 * supplémentaire (200 € = 3 personnes). En dessous de 100 € (tarif réduit) : une personne.
 */
export function siegesCouverts(c: CotisationOdoo): number {
  const m = montantAnnuel(c);
  if (m === null || m < 100) return 1;
  return 1 + Math.floor((m - 100 + 0.001) / 50);
}

/** Toujours valable à la date donnée (échéance = prochaine facture, sinon date de fin). */
export function encoreValable(c: CotisationOdoo, aujourdHui = new Date()): boolean {
  const fin = c.prochaine_facture ?? c.fin;
  return !fin || new Date(fin) >= new Date(aujourdHui.toISOString().slice(0, 10));
}
