import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "yaml";

/** Valeur manquante dans data/contenu.yaml : affichée « à compléter », jamais inventée. */
export const A_COMPLETER = "a_completer";
export const manque = (v: unknown) => v === undefined || v === null || v === "" || v === A_COMPLETER;

export interface Lien { titre: string; texte: string; lien: string }
export interface ProfilAccueil { id: string; libelle: string; titre: string; texte: string; directions: Lien[]; action: { texte: string; lien: string } }
export interface Element { titre: string; texte: string; etat?: string; lien?: string }
export interface Contenu {
  chiffres: { fort: string; texte: string; source?: string }[];
  profils_accueil: ProfilAccueil[];
  programmes: (Element & { ou: string })[];
  parcours: { nom: string; texte: string }[];
  ressources: (Element & { type: string })[];
  agenda: (Element & { quand: string })[];
  projets: (Element & { nature: "encours" | "idee" | "realisation"; famille: string })[];
  contact: Record<string, string>;
  liens: Record<string, string>;
  carte?: { pays?: string[] };
  partenaires?: Record<string, { titre: string; partenariat?: string; forme?: string; liste: { nom: string; precision?: string; lien?: string; logo?: string }[] }>;
  /** Adhésion simplifiée (3/12) : la carte unique de /adherer, les statuts, les sièges et les questions fréquentes. */
  adhesion?: { texte: string; precision?: string; solidaire?: string; statuts_titre?: string; statuts: { nom: string; texte: string }[]; sieges?: string; avantages?: string[]; faq: { q: string; r: string; puces?: string[] }[] };
  /** Page « Faire réseau » (/faire-reseau) : les mutualisations entre lieux. */
  faire_reseau?: { intro: string; mutualisations: { id: string; titre: string; texte: string; exemples?: string[]; etat: string; lien?: string; lien_texte?: string; appel?: string; appel_texte?: string }[] };
  /** Offre de services (/services), séparée de l'adhésion ; prix « a_completer » = à préciser. */
  services?: { titre: string; pour: string; prix: string; lien?: string; tarif_jour?: number; jours?: number | string; jours_exemple?: boolean }[];
  expeditions?: {
    intro: string;
    liste: { id: string; titre: string; quand: string; texte: string; pour: string; prix: string; engagement?: string;
      calendrier?: { quand: string; quoi: string; cle?: boolean }[]; etapes?: { titre: string; texte: string }[];
      candidater?: string; suivre?: string; source?: string; contact?: string }[];
    communaute?: { titre: string; texte: string; axes: string[]; parcours: { quand: string; quoi: string }[] };
  };
}

let cache: Contenu | null = null;

export function chargerContenu(chemin = resolve(process.cwd(), "data/contenu.yaml")): Contenu {
  if (cache) return cache;
  cache = parse(readFileSync(chemin, "utf8")) as Contenu;
  return cache;
}

/** Prix d'un service au forfait (T1, 10/12) : tarif journalier × jours, HTVA ; sans jours fixés, le tarif journalier. */
export function prixService(x: { prix: string; tarif_jour?: number; jours?: number | string; jours_exemple?: boolean }): string {
  if (!x.tarif_jour) return x.prix;
  const eur = (n: number) => `${n.toLocaleString("fr-BE")} €`;
  // « Sur devis » avec une base journalière (offre de réalisation, décision de PA du 15/12).
  if (x.prix === "Sur devis") return `Sur devis, sur la base de ${eur(x.tarif_jour)} HTVA par jour`;
  if (typeof x.jours !== "number") return `Forfait sur la base de ${eur(x.tarif_jour)} HTVA par jour`;
  const jours = `${x.jours} ${x.jours > 1 ? "jours" : "jour"}`;
  // Durée donnée comme exemple (décision de PA du 15/12) : le prix réel suit la durée convenue.
  return x.jours_exemple
    ? `Par exemple ${eur(x.tarif_jour * x.jours)} HTVA pour ${jours} (${eur(x.tarif_jour)} par jour ; durée ajustée à chaque situation)`
    : `Forfait ${eur(x.tarif_jour * x.jours)} HTVA (${jours} × ${eur(x.tarif_jour)})`;
}
