// Cadre pour rejoindre un projet (décisions de PA du 8/12, option B) : les rubriques, leurs choix, et un modèle par type
// de projet pour aider le ou la référent·e à écrire un premier cadre. L'enveloppe ne se règle pas ici : elle se décide dans
// le contrat de la quête sur ChangeTheGame. Les choix fermés sont aussi contrôlés par la base (verifier_modalites).
import type { TypeChantier } from "./base";

export interface Modalites {
  reunions?: "aucune" | "ponctuelles" | "regulieres";
  reunions_note?: string;
  enveloppe?: "absente" | "prevue";
  attentes?: string;
  confidentialite_niveau?: "ouverte" | "interne" | "intime";
  confidentialite?: string;
  type_groupe?: "transparent" | "semi_transparent" | "ferme";
  qui_peut_entrer?: string;
  duree?: string;
  sortie?: string;
}
export interface Brouillon { intention: string; modalites: Modalites }

export const REUNIONS: Record<NonNullable<Modalites["reunions"]>, string> = {
  aucune: "Pas de réunion attendue",
  ponctuelles: "Quelques réunions ponctuelles",
  regulieres: "Réunions régulières",
};
export const ENVELOPPE: Record<NonNullable<Modalites["enveloppe"]>, string> = {
  absente: "Pas d'enveloppe",
  prevue: "Une enveloppe est prévue",
};
export const CONFIDENTIALITE: Record<NonNullable<Modalites["confidentialite_niveau"]>, string> = {
  ouverte: "Ouverte : les contenus peuvent circuler",
  interne: "Interne : les contenus restent dans le groupe",
  intime: "Intime : ce qui se dit reste entre les personnes présentes",
};
export const TYPE_GROUPE: Record<NonNullable<Modalites["type_groupe"]>, string> = {
  transparent: "Transparent : le projet et ses avancées sont visibles de tous",
  semi_transparent: "Semi-transparent : visibles des membres de Trois-Tiers",
  ferme: "Fermé : visibles de l'équipe seule",
};
export const MODES_ENTREE = {
  ouvert: "Ouvert : on entre dès qu'on a validé le cadre et ses modalités",
  sous_validation: "Sous validation : le ou la référent·e accepte ou refuse chaque demande",
  ferme: "Fermé : sur invitation du référent ou de la coordination seulement",
} as const;
export type ModeEntree = keyof typeof MODES_ENTREE;

/** Rubriques du cadre, dans l'ordre d'affichage, avec une aide d'écriture pour le ou la référent·e. */
export const RUBRIQUES = [
  { cle: "intention", titre: "Intention du projet", aide: "Pourquoi ce projet existe, ce qu'il veut changer, en deux ou trois phrases." },
  { cle: "reunions", titre: "Engagements", aide: "Les réunions attendues ; précisez le rythme et le format dans la note (une heure par mois en ligne, par exemple)." },
  { cle: "enveloppe", titre: "Enveloppe", aide: "S'il y a de l'argent à partager, le montant et la répartition se décident dans le contrat de la quête sur ChangeTheGame." },
  { cle: "attentes", titre: "Ce qu'on attend des membres", aide: "Le temps à donner, les contributions, l'état d'esprit." },
  { cle: "confidentialite", titre: "Confidentialité et intimité", aide: "Ce qui peut sortir du groupe, ce qui reste dedans, l'usage des contenus produits." },
  { cle: "type_groupe", titre: "Type de groupe", aide: "Qui voit le projet : à chaque publication du cadre, ce choix règle la visibilité de la fiche (transparent = public, semi-transparent = membres, fermé = l'équipe seule)." },
  { cle: "qui_peut_entrer", titre: "Qui peut entrer", aide: "Les profils attendus : membres de Trois-Tiers, accompagnant·es, lieux concernés…" },
  { cle: "duree", titre: "Durée", aide: "Le temps du projet, ou le rythme des points d'étape s'il est au long cours." },
  { cle: "sortie", titre: "Conditions de sortie", aide: "Comment on quitte le projet, ce qu'on transmet en partant." },
] as const;

/** Nombre de rubriques remplies (sur 9), pour indiquer au référent ce qui manque. */
export function rubriquesRemplies(b: Brouillon): number {
  const m = b.modalites;
  return [b.intention, m.reunions, m.enveloppe, m.attentes, m.confidentialite_niveau, m.type_groupe, m.qui_peut_entrer, m.duree, m.sortie]
    .filter((v) => typeof v === "string" && v.trim() !== "").length;
}

/** Un premier cadre à adapter, selon le type du projet. Rien n'est publié sans que le référent relise. */
export const MODELES: Record<TypeChantier, Brouillon> = {
  gt: {
    intention: "Mettre en commun nos pratiques autour de [thème], produire ensemble des repères utiles à tout le réseau.",
    modalites: {
      reunions: "regulieres", reunions_note: "Une rencontre par mois, en ligne, d'une heure et demie.", enveloppe: "absente",
      attentes: "Partager ses pratiques, relire les productions du groupe, contribuer à au moins une production par an.",
      confidentialite_niveau: "interne", confidentialite: "Les échanges restent dans le groupe ; les productions sont partagées sous licence CC BY-SA.",
      type_groupe: "transparent", qui_peut_entrer: "Tout membre de Trois-Tiers concerné par le sujet.",
      duree: "Groupe au long cours, avec un point d'étape chaque année.", sortie: "On quitte le groupe quand on veut, en prévenant le ou la référent·e.",
    },
  },
  mission_accompagnants: {
    intention: "Accompagner [lieu] dans [enjeu], à son rythme et selon ses choix.",
    modalites: {
      reunions: "ponctuelles", reunions_note: "Réunions d'équipe aux étapes clés de la mission.", enveloppe: "prevue",
      attentes: "Respecter le rythme et les décisions du lieu, tenir ses engagements de calendrier, partager ses notes avec l'équipe.",
      confidentialite_niveau: "intime", confidentialite: "Ce qui se dit sur le lieu et ses personnes reste dans l'équipe ; rien n'est publié sans l'accord du lieu.",
      type_groupe: "ferme", qui_peut_entrer: "Les accompagnant·es choisi·es pour la mission, avec l'accord de la coordination.",
      duree: "Le temps de la mission.", sortie: "Prévenir le ou la référent·e et transmettre ses notes à l'équipe.",
    },
  },
  mission_interne: {
    intention: "Faire avancer [objectif] pour le réseau Trois-Tiers.",
    modalites: {
      reunions: "ponctuelles", enveloppe: "absente",
      attentes: "Prendre en charge au moins une tâche et tenir l'équipe au courant.",
      confidentialite_niveau: "interne", type_groupe: "semi_transparent",
      qui_peut_entrer: "Membres de Trois-Tiers prêts à donner un peu de temps.", duree: "Jusqu'à l'objectif atteint.",
      sortie: "Transmettre ses tâches en cours avant de partir.",
    },
  },
  socle: {
    intention: "Faire tourner [fonction] de Trois-Tiers.",
    modalites: {
      reunions: "regulieres", enveloppe: "absente", attentes: "Suivre les décisions de la coordination et documenter ce qu'on fait.",
      confidentialite_niveau: "interne", type_groupe: "ferme", qui_peut_entrer: "L'équipe de coordination.",
      duree: "Permanent.", sortie: "Passer le relais à une autre personne de l'équipe.",
    },
  },
  piste: {
    intention: "Explorer [idée] et décider si elle mérite de devenir un projet.",
    modalites: {
      reunions: "aucune", enveloppe: "absente", attentes: "Partager ce qu'on trouve : contacts, lectures, exemples.",
      confidentialite_niveau: "ouverte", type_groupe: "transparent", qui_peut_entrer: "Tout membre curieux du sujet.",
      duree: "Trois mois d'exploration, puis on décide.", sortie: "Libre.",
    },
  },
  opportunite: {
    intention: "Répondre à [appel ou opportunité] avant [échéance].",
    modalites: {
      reunions: "ponctuelles", enveloppe: "prevue", attentes: "Contribuer à la réponse dans les délais.",
      confidentialite_niveau: "interne", type_groupe: "semi_transparent", qui_peut_entrer: "Les membres concernés par l'appel.",
      duree: "Jusqu'à l'échéance, puis jusqu'à la fin du projet si la réponse est retenue.", sortie: "Prévenir avant l'échéance.",
    },
  },
};

/** Lit les rubriques d'un formulaire (choix fermés filtrés, notes limitées à 2000 caractères). */
export function lireModalites(f: FormData): Modalites {
  const texte = (n: string) => String(f.get(n) ?? "").trim().slice(0, 2000) || undefined;
  const choix = <T extends string>(n: string, permis: Record<T, string>) => {
    const v = String(f.get(n) ?? "");
    return v in permis ? (v as T) : undefined;
  };
  const m: Modalites = {
    reunions: choix("reunions", REUNIONS), reunions_note: texte("reunions_note"), enveloppe: choix("enveloppe", ENVELOPPE),
    attentes: texte("attentes"), confidentialite_niveau: choix("confidentialite_niveau", CONFIDENTIALITE),
    confidentialite: texte("confidentialite"), type_groupe: choix("type_groupe", TYPE_GROUPE),
    qui_peut_entrer: texte("qui_peut_entrer"), duree: texte("duree"), sortie: texte("sortie"),
  };
  return Object.fromEntries(Object.entries(m).filter(([, v]) => v !== undefined)) as Modalites;
}

/** Le cadre en texte, à recopier comme contrat en brouillon de la quête (tant que CTG ne le reçoit pas tout seul). */
export function cadreEnTexte(version: number, intention: string, m: Modalites): string {
  const l: string[] = [`Cadre pour rejoindre (version ${version})`, "", `Intention : ${intention}`];
  if (m.reunions) l.push(`Engagements : ${REUNIONS[m.reunions]}${m.reunions_note ? ` (${m.reunions_note})` : ""}`);
  if (m.enveloppe) l.push(`Enveloppe : ${ENVELOPPE[m.enveloppe]}`);
  if (m.attentes) l.push(`Ce qu'on attend des membres : ${m.attentes}`);
  if (m.confidentialite_niveau) l.push(`Confidentialité : ${CONFIDENTIALITE[m.confidentialite_niveau]}${m.confidentialite ? ` (${m.confidentialite})` : ""}`);
  if (m.type_groupe) l.push(`Type de groupe : ${TYPE_GROUPE[m.type_groupe]}`);
  if (m.qui_peut_entrer) l.push(`Qui peut entrer : ${m.qui_peut_entrer}`);
  if (m.duree) l.push(`Durée : ${m.duree}`);
  if (m.sortie) l.push(`Sortie : ${m.sortie}`);
  return l.join("\n");
}
