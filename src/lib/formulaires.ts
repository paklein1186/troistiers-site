/**
 * Formulaires de partage (étape 6 de l'audit, décision de PA du 1er décembre 2026) : contact et premier appel, proposer un
 * événement, proposer un Tiers à Tiers, partager une ressource. Les messages vont dans la base Trois-Tiers
 * (messages_site) et arrivent dans /membre/coordination/messages. Les champs sont décrits ici, pas dans les pages.
 */
export type TypeMessage = "contact" | "evenement" | "tiers_a_tiers" | "ressource" | DemandeBadge;
/** Demandes de badge du Handbook (3/12) : réservées aux personnes connectées (/membre/demander/<segment>). */
export type DemandeBadge = "carte_accompagnant" | "effectif" | "reprise_odoo";
export interface Champ {
  id: string;
  libelle: string;
  genre: "texte" | "long" | "url" | "date" | "choix" | "tel";
  requis?: boolean;
  max?: number;
  choix?: string[];
  aide?: string;
}
export interface Formulaire { type: TypeMessage; titre: string; intro: string; envoyer: string; merci: string; champs: Champ[] }

export const FORMULAIRES: Record<TypeMessage, Formulaire> = {
  contact: {
    type: "contact",
    titre: "Nous écrire",
    intro: "Une idée de lieu, un lieu à faire grandir, une question de territoire ? Décrivez votre situation : nous vous orientons vers la bonne personne, et vous proposons un premier appel gratuit de 30 minutes si c'est utile.",
    envoyer: "Envoyer",
    merci: "Merci, votre message est bien arrivé. L'équipe vous répond par e-mail.",
    champs: [
      { id: "sujet", libelle: "Votre demande concerne", genre: "choix", requis: true,
        choix: ["Un premier appel (projet de lieu)", "Un accompagnement sur mesure", "Adhésion et réseau", "Partenariat, presse", "Autre"] },
      { id: "projet", libelle: "Votre projet, lieu ou organisation", genre: "texte", max: 200 },
      { id: "telephone", libelle: "Téléphone (si vous préférez être rappelé·e)", genre: "tel", max: 40 },
      { id: "demande", libelle: "Votre message", genre: "long", requis: true, max: 4000 },
    ],
  },
  evenement: {
    type: "evenement",
    titre: "Proposer un événement",
    intro: "Votre lieu organise une rencontre, un atelier, une porte ouverte qui intéresse le réseau ? Proposez-le : l'équipe le relit avant de l'annoncer dans l'agenda.",
    envoyer: "Proposer l'événement",
    merci: "Merci ! L'équipe relit votre proposition et vous écrit avant de l'annoncer.",
    champs: [
      { id: "titre", libelle: "Titre de l'événement", genre: "texte", requis: true, max: 200 },
      { id: "date", libelle: "Date", genre: "date", requis: true },
      { id: "heure", libelle: "Heure", genre: "texte", max: 40, aide: "Par exemple : 14 h - 17 h" },
      { id: "lieu", libelle: "Lieu (ou « en ligne »)", genre: "texte", requis: true, max: 200 },
      { id: "description", libelle: "Description", genre: "long", requis: true, max: 3000 },
      { id: "lien", libelle: "Lien d'information ou d'inscription", genre: "url", max: 500 },
    ],
  },
  tiers_a_tiers: {
    type: "tiers_a_tiers",
    titre: "Proposer un Tiers à Tiers",
    intro: "Un thème, une personne ressource, une envie de creuser ensemble : c'est tout ce qu'il faut pour ouvrir un prochain rendez-vous Tiers à Tiers.",
    envoyer: "Proposer le thème",
    merci: "Merci ! L'équipe revient vers vous pour construire la rencontre.",
    champs: [
      { id: "theme", libelle: "Le thème", genre: "texte", requis: true, max: 200 },
      { id: "pourquoi", libelle: "Pourquoi ce sujet, ce qu'il soulève dans vos lieux", genre: "long", requis: true, max: 3000 },
      { id: "personne_ressource", libelle: "Une personne ressource pour ouvrir la discussion (vous, ou quelqu'un d'autre)", genre: "texte", max: 300 },
      { id: "periode", libelle: "Période souhaitée", genre: "texte", max: 100 },
    ],
  },
  ressource: {
    type: "ressource",
    titre: "Partager une ressource",
    intro: "Un guide, une étude, un outil, un article utile aux lieux ? Partagez-le : l'équipe le relit avant de l'ajouter aux ressources du site.",
    envoyer: "Partager",
    merci: "Merci ! L'équipe relit la ressource avant de l'ajouter.",
    champs: [
      { id: "titre", libelle: "Titre", genre: "texte", requis: true, max: 200 },
      { id: "lien", libelle: "Lien", genre: "url", requis: true, max: 500 },
      { id: "genre", libelle: "Type", genre: "choix", choix: ["Guide ou outil", "Étude ou rapport", "Article", "Vidéo ou podcast", "Autre"] },
      { id: "pourquoi", libelle: "En quoi elle est utile", genre: "long", max: 2000 },
    ],
  },
  carte_accompagnant: {
    type: "carte_accompagnant",
    titre: "Demander la carte Accompagnant",
    intro: "La carte Accompagnant ouvre les outils du bureau AMO (configurateur, référentiel, charte) et le travail sur les missions d'accompagnement. Elle est validée par le lead du bureau AMO, qui vous répond par e-mail.",
    envoyer: "Envoyer la demande",
    merci: "Merci ! Votre demande est transmise au bureau AMO. Vous recevrez une réponse par e-mail ; la carte apparaîtra ensuite dans votre espace.",
    champs: [
      { id: "parcours", libelle: "Votre pratique d'accompagnement (métier, années, types de lieux)", genre: "long", requis: true, max: 3000 },
      { id: "structure", libelle: "Votre structure (si vous en avez une)", genre: "texte", max: 200 },
      { id: "motivation", libelle: "Ce que vous souhaitez faire avec le réseau d'accompagnants", genre: "long", max: 2000 },
      { id: "lien", libelle: "Un lien qui présente votre travail", genre: "url", max: 500 },
    ],
  },
  effectif: {
    type: "effectif",
    titre: "Demander à devenir effectif",
    intro: "Les membres effectifs participent à l'assemblée générale et votent. La demande est actée par l'assemblée générale ; l'équipe vous dit quand elle sera examinée.",
    envoyer: "Envoyer la demande",
    merci: "Merci ! L'équipe inscrit votre demande à l'ordre du jour de la prochaine assemblée générale et vous écrit.",
    champs: [
      { id: "motivation", libelle: "Pourquoi souhaitez-vous devenir effectif ?", genre: "long", requis: true, max: 3000 },
      { id: "engagement", libelle: "Votre engagement dans le réseau (lieu, missions, groupes de travail)", genre: "long", max: 2000 },
    ],
  },
  // Option C de PA du 10/12 : reprise d'une cotisation payée sur l'ancien système (Odoo). La coordination rapproche la
  // demande de la liste Odoo (cotisations_odoo), puis donne l'adhésion ou les sièges sur ChangeTheGame.
  reprise_odoo: {
    type: "reprise_odoo",
    titre: "J'ai déjà cotisé sur l'ancien système",
    intro: "Vous avez payé votre cotisation à Trois-Tiers avant l'arrivée de ce site, pour vous ou pour une structure ? Elle reste valable jusqu'à son échéance. Dites-nous qui a cotisé : l'équipe retrouve le paiement et active votre adhésion, ou les sièges de votre structure, sur ChangeTheGame.",
    envoyer: "Faire valoir ma cotisation",
    merci: "Merci ! L'équipe retrouve votre paiement et vous écrit dès que l'adhésion (ou les sièges) est active.",
    champs: [
      { id: "pour", libelle: "La cotisation a été payée", genre: "choix", requis: true, choix: ["Pour moi", "Pour une structure"] },
      { id: "structure", libelle: "Nom de la structure (lieu, organisation…)", genre: "texte", max: 200,
        aide: "Si la cotisation était au nom d'une structure. Ses sièges lui appartiennent : vous en devenez le ou la référent·e." },
      { id: "payeur", libelle: "Nom sous lequel le paiement a été fait, s'il diffère", genre: "texte", max: 200 },
      { id: "reference", libelle: "Référence de commande ou de facture (facultatif)", genre: "texte", max: 60, aide: "Par exemple S00042, sur la facture reçue." },
      { id: "personnes", libelle: "Pour une structure : qui doit recevoir un siège ? (noms et e-mails)", genre: "long", max: 2000 },
    ],
  },
};

/** Adresse de la page de chaque formulaire. */
export const ADRESSE: Record<TypeMessage, string> = {
  contact: "/contact",
  evenement: "/proposer/evenement",
  tiers_a_tiers: "/proposer/tiers-a-tiers",
  ressource: "/proposer/ressource",
  carte_accompagnant: "/membre/demander/carte-accompagnant",
  effectif: "/membre/demander/effectif",
  reprise_odoo: "/membre/demander/reprise",
};
export const demandeDeSegment = (s: string): DemandeBadge | null =>
  ({ "carte-accompagnant": "carte_accompagnant", effectif: "effectif", reprise: "reprise_odoo" } as Record<string, DemandeBadge>)[s] ?? null;
export const typeDeSegment = (s: string): TypeMessage | null =>
  ({ evenement: "evenement", "tiers-a-tiers": "tiers_a_tiers", ressource: "ressource" } as Record<string, TypeMessage>)[s] ?? null;

export const LIBELLE_TYPE: Record<TypeMessage, string> = {
  contact: "Contact", evenement: "Événement proposé", tiers_a_tiers: "Tiers à Tiers proposé", ressource: "Ressource partagée",
  carte_accompagnant: "Demande de carte Accompagnant", effectif: "Demande pour devenir effectif",
  reprise_odoo: "Cotisation de l'ancien système à reprendre",
};

const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const URL_PUBLIQUE = /^https?:\/\/[^\s/$.?#][^\s]*$/i;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

export interface Saisie { nom: string; email: string; champs: Record<string, string> }
export type Verdict = { ok: true; saisie: Saisie } | { ok: false; erreurs: Record<string, string>; valeurs: Record<string, string> };

/**
 * Lit et vérifie un envoi. `piege` : champ caché que seuls les robots remplissent (le message est alors ignoré
 * sans erreur visible : voir `estRobot`).
 */
export function verifier(f: Formulaire, donnees: Record<string, string>): Verdict {
  const valeurs: Record<string, string> = {};
  const erreurs: Record<string, string> = {};
  const lire = (id: string, max: number) => (valeurs[id] = (donnees[id] ?? "").replace(/\r\n/g, "\n").trim().slice(0, max));
  const nom = lire("nom", 200);
  const email = lire("email", 254);
  if (!nom) erreurs.nom = "Indiquez votre nom.";
  if (!EMAIL.test(email)) erreurs.email = "Indiquez une adresse e-mail valide.";
  const champs: Record<string, string> = {};
  for (const c of f.champs) {
    const v = lire(c.id, c.max ?? 500);
    if (!v) {
      if (c.requis) erreurs[c.id] = "Ce champ est nécessaire.";
      continue;
    }
    if (c.genre === "url" && !URL_PUBLIQUE.test(v)) erreurs[c.id] = "Indiquez une adresse qui commence par https://";
    else if (c.genre === "date" && !DATE.test(v)) erreurs[c.id] = "Indiquez une date.";
    else if (c.genre === "choix" && c.choix && !c.choix.includes(v)) erreurs[c.id] = "Choisissez une proposition.";
    else champs[c.id] = v;
  }
  if (Object.keys(erreurs).length) return { ok: false, erreurs, valeurs };
  return { ok: true, saisie: { nom, email: email.toLowerCase(), champs } };
}

export const estRobot = (donnees: Record<string, string>) => Boolean((donnees.site_web ?? "").trim());

// Garde-fou contre les envois en rafale : au plus 5 messages par adresse IP et par quart d'heure (mémoire du serveur).
const FENETRE = 15 * 60_000;
const PLAFOND = 5;
const envois = new Map<string, number[]>();
export function autoriserEnvoi(ip: string, maintenant = Date.now()): boolean {
  const recents = (envois.get(ip) ?? []).filter((t) => maintenant - t < FENETRE);
  if (recents.length >= PLAFOND) {
    envois.set(ip, recents);
    return false;
  }
  recents.push(maintenant);
  envois.set(ip, recents);
  if (envois.size > 5000) for (const [k, v] of envois) if (!v.some((t) => maintenant - t < FENETRE)) envois.delete(k);
  return true;
}
