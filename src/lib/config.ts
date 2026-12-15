import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "yaml";

export type Niveau = "aucun" | "resume" | "agrege" | "filtre" | "complet";
export const NIVEAUX: Niveau[] = ["aucun", "resume", "agrege", "filtre", "complet"];

export interface RegleAcces {
  tous?: Niveau;
  badges?: Record<string, Niveau>;
  profils?: Record<string, Niveau>;
}

export interface Espace {
  libelle: string;
  groupe: "public" | "membre" | "cle" | "gouvernance" | "outil" | "pilote";
  /** Une phrase pour présenter l'espace ou l'outil. */
  description?: string;
  acces: RegleAcces;
  portee?: "projet" | "territoire";
  source?: string;
  lien?: string;
  sur_inscription?: boolean;
  /** Niveau « resume » d'un espace à l'essai : nombre de réponses permises (entretien d'essai de nourrir_lieu). */
  essai?: number;
  /** Enquêtes Space2 ouvertes en entier sans adhésion, à toute personne connectée (nourrir_lieu, décision du 15/12). */
  enquetes_ouvertes?: { id: string; titre: string }[];
}

export interface Profil {
  libelle: string;
  description?: string;
  payeur_distinct?: boolean;
  badges: string[];
}

export interface Badge {
  libelle: string;
  attribue_par: string;
  duree?: string;
  expire_avec?: string;
  portees?: string[];
  /** statut (tenu par ChangeTheGame), carte (carte d'accès) ou fonction (rôle dans l'association) ; Handbook du 3/12. */
  famille?: "statut" | "carte" | "fonction";
  /** Badges que celui-ci vaut aussi pour les accès (ex. accompagnant compte comme adherent). */
  compte_comme?: string[];
}

export interface Communaute {
  version: number;
  communaute: { id: string; nom: string; source_comptes: string; guilde_ctg: string | null; devise: string };
  badges: Record<string, Badge>;
  profils: Record<string, Profil>;
  espaces: Record<string, Espace>;
  assistants: Record<string, unknown>;
  /**
   * Pilote (étape 3 de la décision D du 27/11) : version du contrat de données et interrupteurs des fonctions ajoutées
   * par paquet (docs/pilote/NOUVEAUTES.md). Une fonction absente ou à false est désactivée.
   */
  pilote?: { contrat?: string; fonctions?: Record<string, boolean> };
}

/** Une fonction du Pilote ajoutée par paquet est-elle active pour cette communauté ? (désactivée par défaut) */
export const fonctionPilote = (c: Communaute, id: string): boolean => c.pilote?.fonctions?.[id] === true;

let cache: Communaute | null = null;

/** Lit communaute.yaml une fois, puis le garde en mémoire. */
export function chargerCommunaute(chemin = resolve(process.cwd(), "communaute.yaml")): Communaute {
  if (cache) return cache;
  const brut = parse(readFileSync(chemin, "utf8")) as Communaute;
  valider(brut);
  cache = brut;
  return brut;
}

/** Vérifie que chaque badge, profil et niveau cité existe, pour qu'une faute de frappe ne passe pas en silence. */
export function valider(c: Communaute): void {
  const erreurs: string[] = [];
  for (const [id, p] of Object.entries(c.profils)) {
    for (const b of p.badges) if (!c.badges[b]) erreurs.push(`profil ${id} : badge inconnu « ${b} »`);
  }
  for (const [id, b] of Object.entries(c.badges)) {
    if (b.famille && !["statut", "carte", "fonction"].includes(b.famille)) erreurs.push(`badge ${id} : famille inconnue « ${b.famille} »`);
    for (const x of b.compte_comme ?? []) if (!c.badges[x] || x === id) erreurs.push(`badge ${id} : compte_comme inconnu « ${x} »`);
  }
  for (const [id, v] of Object.entries(c.pilote?.fonctions ?? {})) {
    if (!/^[a-z0-9-]{3,60}$/.test(id)) erreurs.push(`pilote.fonctions : identifiant invalide « ${id} »`);
    if (typeof v !== "boolean") erreurs.push(`pilote.fonctions.${id} : true ou false attendu`);
  }
  if (c.pilote?.contrat && !/^1\.[0-9]+$/.test(String(c.pilote.contrat))) erreurs.push(`pilote.contrat : « ${c.pilote.contrat} » (attendu 1.x)`);
  for (const [id, e] of Object.entries(c.espaces)) {
    const { tous, badges = {}, profils = {} } = e.acces;
    if (tous && !NIVEAUX.includes(tous)) erreurs.push(`espace ${id} : niveau inconnu « ${tous} »`);
    for (const [b, n] of Object.entries(badges)) {
      if (!c.badges[b]) erreurs.push(`espace ${id} : badge inconnu « ${b} »`);
      if (!NIVEAUX.includes(n)) erreurs.push(`espace ${id} : niveau inconnu « ${n} »`);
    }
    for (const [p, n] of Object.entries(profils)) {
      if (!c.profils[p]) erreurs.push(`espace ${id} : profil inconnu « ${p} »`);
      if (!NIVEAUX.includes(n)) erreurs.push(`espace ${id} : niveau inconnu « ${n} »`);
    }
  }
  if (erreurs.length) throw new Error("communaute.yaml invalide :\n- " + erreurs.join("\n- "));
}
