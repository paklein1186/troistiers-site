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
  services?: { titre: string; pour: string; prix: string; lien?: string; tarif_jour?: number; jours?: number | string }[];
}

let cache: Contenu | null = null;

export function chargerContenu(chemin = resolve(process.cwd(), "data/contenu.yaml")): Contenu {
  if (cache) return cache;
  cache = parse(readFileSync(chemin, "utf8")) as Contenu;
  return cache;
}

/** Prix d'un service au forfait (T1, 10/12) : tarif journalier × jours, HTVA ; sans jours fixés, le tarif journalier. */
export function prixService(x: { prix: string; tarif_jour?: number; jours?: number | string }): string {
  if (!x.tarif_jour) return x.prix;
  const eur = (n: number) => `${n.toLocaleString("fr-BE")} €`;
  return typeof x.jours === "number"
    ? `Forfait ${eur(x.tarif_jour * x.jours)} HTVA (${x.jours} ${x.jours > 1 ? "jours" : "jour"} × ${eur(x.tarif_jour)})`
    : `Forfait sur la base de ${eur(x.tarif_jour)} HTVA par jour`;
}
