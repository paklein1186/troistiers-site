/**
 * Actualités et opportunités venues du Pilote (contrat 1.2, option A du 1er décembre 2026). Les données vivent dans la base
 * Trois-Tiers (importer_pilote_com) ; le site les affiche selon le gradient (public N0, adhérents N2), derrière les
 * interrupteurs pilote.fonctions.communications et pilote.fonctions.opportunites de communaute.yaml.
 */
import type { AstroCookies } from "astro";
import { acteurConnecte } from "./acteur";
import { baseConfiguree, importerPiloteCom, type BilanCom } from "./base";
import { chargerCommunaute, fonctionPilote } from "./config";

export const comActive = () => baseConfiguree() && fonctionPilote(chargerCommunaute(), "communications");
export const oppActive = () => baseConfiguree() && fonctionPilote(chargerCommunaute(), "opportunites");

/** Personne connectée (pour le gradient), ou null : vue publique. */
export const lecteur = async (cookies: AstroCookies, connecte: boolean) => (connecte ? acteurConnecte(cookies) : null);

/** Après l'import principal : communications, opportunités et fiches, si un des paquets est actif. Ne jette jamais. */
export async function importerComSiActif(source: string, donnees: unknown, acteur: string | null): Promise<BilanCom | null> {
  if (!comActive() && !oppActive()) return null;
  try {
    return await importerPiloteCom(source, donnees, acteur);
  } catch (e) {
    console.error("Pilote (communications) :", e);
    return null;
  }
}

export const LIGNES: Record<string, string> = {
  lieu: "Lieux du réseau", capitalisation: "Capitalisation", evenement: "Événement", chantier: "Chantier", gt: "Groupe de travail",
  plateforme: "Plateforme", portes_ouvertes: "Portes ouvertes", newsletter: "Lettre", agenda_reseau: "Agenda du réseau",
  forum: "Forum", opportunite: "Opportunité", express: "En bref",
};
export const AXES: Record<string, string> = {
  levee: "Levée de fonds", rural: "Ruralité", carto: "Cartographie", europe: "Europe", coopemp: "Coopération et emploi",
  amo: "Accompagnement", argent: "Financement",
};

const JOUR = new Intl.DateTimeFormat("fr-BE", { timeZone: "Europe/Brussels", day: "numeric", month: "long", year: "numeric" });
export const dateCourte = (iso: string | null) => (iso ? JOUR.format(new Date(iso.length === 10 ? `${iso}T12:00:00Z` : iso)) : "");
/** Les premiers mots d'un texte, coupés proprement. */
export const extrait = (t: string | null, n = 220) => {
  if (!t) return "";
  const s = t.replace(/\s+/g, " ").trim();
  return s.length <= n ? s : `${s.slice(0, s.lastIndexOf(" ", n) > 0 ? s.lastIndexOf(" ", n) : n)}…`;
};
