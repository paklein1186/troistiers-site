import { NIVEAUX, type Communaute, type Niveau } from "./config";

/** Un badge porté par une personne. Les badges « actif » ont une portée et une date de fin. */
export interface BadgePorte {
  id: string;
  portee?: { type: "projet" | "territoire"; id: string };
  expire_le?: string; // date ISO ; absent = sans fin
  /** Badge déduit d'un autre (compte_comme de communaute.yaml) : celui qui le donne. */
  via?: string;
}

/** Ce que le site sait d'une personne connectée (reçu de ChangeTheGame à la connexion). */
export interface Utilisateur {
  email: string;
  nom?: string;
  profil: string;
  badges: BadgePorte[];
  /** Comment la personne adhère (adhesion_par de CTG) ; absent = inconnu (jamais « pas adhérent »). */
  adhesion?: Adhesion;
  /** Badges d'appartenance (adhésion simplifiée du 3/12), dans la guilde Trois-Tiers ; absent = inconnu. */
  appartenances?: Appartenance[];
  /** Les entités dont la personne est référente des sièges (des nombres seulement). */
  referent?: SiegesEntite[];
  /** La page « Rejoindre » de la guilde sur ChangeTheGame (liens.rejoindre). */
  lien_rejoindre?: string;
}

/** Une entité de ChangeTheGame : une guilde (lieu, réseau, collectif) ou une organisation. */
export interface Entite {
  id: string;
  ctg: "GUILD" | "COMPANY";
  nom: string;
  /** Nature de la fiche (entity_kind de CTG) : lieu, reseau, collectif, fondation, acteur_public, acteur_prive, cooperative, association, enseignement, partenaire_territorial, autre. */
  nature?: string;
}
export interface Appartenance extends Entite {
  statut: "validee" | "en_attente";
  referent: boolean;
  territoire?: { id: string; nom: string };
  depuis?: string | null;
  fin?: string | null;
  /** Catégorie d'appartenance de la guilde (Lieux, Partenaires territoriaux, Structures alliées) : un libellé, aucun accès. */
  categorie?: { id: string; nom: string; couleur?: string };
}
export interface Adhesion {
  via: "siege" | "personnelle";
  fin: string | null;
  se_renouvelle: boolean;
  /** Siège payé par quelqu'un d'autre : pour des membres de l'entité, ou offert à un tiers. */
  siege?: { destination: "membres" | "tiers"; paye_par: { nom: string; entite?: Entite } };
}
export interface SiegesEntite { entite: Entite; total: number; occupes: number; libres: number; fin: string | null; se_renouvelle: boolean }

const rang = (n: Niveau) => NIVEAUX.indexOf(n);
const plusOuvert = (a: Niveau, b: Niveau): Niveau => (rang(a) >= rang(b) ? a : b);

/** Badges encore valides à la date donnée. */
export function badgesValides(u: Utilisateur | null, maintenant = new Date()): BadgePorte[] {
  if (!u) return [];
  return u.badges.filter((b) => !b.expire_le || new Date(b.expire_le) > maintenant);
}

/**
 * Niveau d'accès d'une personne à un espace.
 *
 * - On part de la règle « tous » (ce que voit le grand public).
 * - Chaque badge valide et le profil peuvent ouvrir davantage : on garde le niveau le plus ouvert.
 * - Un profil ou un badge valide marqué « aucun » ferme l'espace quoi qu'il arrive (ex. badge Financeur et OA).
 * - Pour un espace à portée (projet, territoire), un badge « actif » n'ouvre que sa propre portée.
 *   Sans contexte précis, il ouvre un niveau « filtre » : la personne voit la liste de ses portées.
 */
export function niveauAcces(
  c: Communaute,
  u: Utilisateur | null,
  espaceId: string,
  contexte?: { portee?: { type: "projet" | "territoire"; id: string } },
  maintenant = new Date(),
): Niveau {
  const espace = c.espaces[espaceId];
  if (!espace) return "aucun";
  const { tous = "aucun", badges = {}, profils = {} } = espace.acces;

  const profil = u?.profil ?? "public";
  if (profils[profil] === "aucun") return "aucun";
  const valides = badgesValides(u, maintenant);
  if (valides.some((b) => badges[b.id] === "aucun")) return "aucun";

  let niveau: Niveau = tous;
  if (profils[profil]) niveau = plusOuvert(niveau, profils[profil]);

  for (const b of valides) {
    const n = badges[b.id];
    if (!n) continue;
    if (espace.portee && b.portee) {
      if (b.portee.type !== espace.portee) continue;
      if (contexte?.portee && contexte.portee.id !== b.portee.id) continue;
    }
    niveau = plusOuvert(niveau, n);
  }
  return niveau;
}

/** Tous les espaces avec le niveau d'accès de la personne, dans l'ordre du fichier. */
export function carteDesAcces(c: Communaute, u: Utilisateur | null) {
  return Object.entries(c.espaces).map(([id, e]) => ({ id, ...e, niveau: niveauAcces(c, u, id) }));
}

export const aLeBadge = (u: Utilisateur | null, badge: string) =>
  badgesValides(u).some((b) => b.id === badge);

/**
 * Ce que l'adhésion ouvrirait à une personne qui n'a pas le badge Adhérent (option 6A de l'audit du 10/12) :
 * les espaces qu'un·e adhérent·e voit plus largement qu'elle, lus dans communaute.yaml (jamais en dur).
 */
export function ceQueAdhesionOuvrirait(c: Communaute, u: Utilisateur | null) {
  const simule: Utilisateur = {
    email: u?.email ?? "", profil: "adherent",
    badges: [...badgesValides(u), { id: "adherent" }],
  };
  return carteDesAcces(c, u)
    .filter((e) => e.groupe !== "public")
    .map((e) => ({ ...e, ouvert: niveauAcces(c, simule, e.id) }))
    .filter((e) => rang(e.ouvert) > rang(e.niveau));
}
