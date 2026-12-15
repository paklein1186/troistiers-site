/**
 * Contenus repris de l'ancien site (étape 4 de l'audit du 1er décembre 2026) : offre d'accompagnement, portefeuille 360°,
 * réseau des accompagnant·es (data/accompagnement.yaml) et archive des rendez-vous Tiers à Tiers (data/tiers-a-tiers.yaml
 * + data/tiers-a-tiers/<id>.md). Modifiables sans toucher au code.
 */
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";
import { parse } from "yaml";
import { markdownEnHtml } from "./artefacts";
import { profilCtg } from "./base";

export interface Accompagnant {
  nom: string; role?: string; bio?: string; photo?: string; structure?: string;
  /** Texte alternatif de la photo (facultatif ; par défaut « Portrait de <nom> »). */
  photo_alt?: string;
  /**
   * Identifiant du profil ChangeTheGame (uuid), seulement si ce profil est visible sur les sites publics
   * (réglage « public_visibility = public » de la personne sur ChangeTheGame). Jamais d'e-mail.
   */
  ctg_profil?: string;
  /** Une sphère, ou plusieurs (review d'Eveline du 10/12, C14) : `sphere: [biosphere, technosphere]`. */
  sphere?: NomSphere | NomSphere[];
  /** reseau : membre du réseau ; expert : expert·e mobilisé·e ponctuellement. */
  groupe?: "reseau" | "expert";
}
export type NomSphere = "generaliste" | "sociosphere" | "technosphere" | "biosphere";
/** Sphères d'un·e accompagnant·e, toujours en liste. */
export const spheresDe = (a: { sphere?: NomSphere | NomSphere[] }): NomSphere[] =>
  a.sphere === undefined ? [] : Array.isArray(a.sphere) ? a.sphere : [a.sphere];
export interface Volet { titre: string; points: string[] }
export interface Portefeuille { titre: string; sphere: string; texte: string; volets: Volet[] }
export interface Sphere { id: string; titre: string; texte: string; /** Sous-titre en clair (retour de Yan du 15/12). */ angle?: string }
export interface Competence { nom: string; contenu: string; livrable: string; sphere: "generaliste" | "sociosphere" | "technosphere" | "biosphere" }
export interface EtapeProjet { id: string; nom: string; verbe: string; resume: string; competences: Competence[] }
export interface Typologie { titre: string; liste: string[]; precision?: string }
export interface Accompagnement {
  sur_mesure: { pourquoi: string; etapes: string[]; formes: string[]; approche: string; realisation?: string; wallonie: string };
  spheres: { intro: string; liste: Sphere[] };
  portefeuille: Portefeuille[];
  etapes_projet: { intro: string; source: string; liste: EtapeProjet[] };
  pour_qui: { intro: string; porteurs: Typologie; lieux: Typologie; maturite: Typologie; vocations: Typologie; situations: Typologie; formats: Typologie };
  accompagnants: Accompagnant[];
}

export interface Rencontre { id: string; titre: string; invite?: string; resume: string; article?: boolean; savoir?: number }
export interface TiersATiers { presentation: string; rencontres: Rencontre[] }

const racine = () => process.cwd();

export function chargerAccompagnement(chemin = resolve(racine(), "data/accompagnement.yaml")): Accompagnement {
  return parse(readFileSync(chemin, "utf8")) as Accompagnement;
}

export function chargerTiersATiers(chemin = resolve(racine(), "data/tiers-a-tiers.yaml")): TiersATiers {
  return parse(readFileSync(chemin, "utf8")) as TiersATiers;
}

export const ID_RENCONTRE = /^[a-z0-9-]{2,60}$/;

/** Texte complet d'une rencontre, en HTML (HTML brut échappé, liens filtrés), ou null s'il n'y a pas d'article. */
export function articleRencontre(id: string, dossier = resolve(racine(), "data/tiers-a-tiers")): string | null {
  if (!ID_RENCONTRE.test(id)) return null;
  const fichier = resolve(dossier, `${id}.md`);
  if (!existsSync(fichier)) return null;
  return markdownEnHtml(readFileSync(fichier, "utf8"));
}

const sansAccents = (s: string) => s.normalize("NFD").replace(/[̀-ͯ]/g, "");

/** « Adrien 'Monkey' Delval » → « AD » : première lettre du premier et du dernier mot. */
export function initialesNom(nom: string): string {
  const mots = sansAccents(nom).replace(/['‘’"][^'‘’"]*['‘’"]/g, " ").split(/\s+/).filter(Boolean);
  if (mots.length === 0) return "";
  const a = mots[0].charAt(0);
  const b = mots.length > 1 ? mots[mots.length - 1].charAt(0) : "";
  return (a + b).toUpperCase();
}

/** Photo d'un·e accompagnant·e (public/accompagnants/<fichier>) si le fichier existe, sinon null. */
export function photoAccompagnant(a: Accompagnant, racines = [resolve(racine(), "public"), resolve(racine(), "dist/client")]): string | null {
  if (!a.photo || !/^[\w.-]+\.(jpe?g|png|webp)$/i.test(a.photo)) return null;
  return racines.some((r) => existsSync(resolve(r, "accompagnants", a.photo!))) ? `/accompagnants/${a.photo}` : null;
}

/** Texte alternatif de la photo : le champ « photo_alt », sinon « Portrait de <nom> » (« d’Adrien » devant une voyelle). */
export const altPhoto = (a: Accompagnant): string =>
  a.photo_alt?.trim() || `Portrait ${/^[aeiouyàâäéèêëîïôöûü]/i.test(a.nom) ? "d’" : "de "}${a.nom}`;

/** Lien vers le profil ChangeTheGame (adresse de la guilde → /users/<id>), ou null si absent ou invalide. */
export function lienProfilCtg(a: Accompagnant, lienGuilde: string | undefined): string | null {
  if (!a.ctg_profil || !lienGuilde) return null;
  return profilCtg(a.ctg_profil, lienGuilde);
}
