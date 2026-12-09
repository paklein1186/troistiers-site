/**
 * Base Trois-Tiers (Supabase dédiée, lot 1 du brief « permissions, badges et opportunités »).
 *
 * Le site y recopie, à chaque lecture du profil ChangeTheGame, la personne et son badge de statut
 * (fonction synchroniser_personne, réservée à la clé service_role). ChangeTheGame reste maître des
 * adhésions ; la base dit ce que chaque niveau voit.
 *
 * Variables (.env, jamais dans le dépôt) : TT_BASE_URL (adresse du projet Supabase) et
 * TT_BASE_SERVICE_KEY (clé secrète « sb_secret_… », ou ancienne clé service_role, de CE projet — pas celle de
 * ChangeTheGame). Sans elles, rien ne se passe.
 */
import type { Utilisateur } from "./acces";

const env = (k: string) => ((import.meta.env?.[k] as string | undefined) || process.env[k]) || undefined;

export const baseConfiguree = () => Boolean(env("TT_BASE_URL") && env("TT_BASE_SERVICE_KEY"));

/** Identifiant ChangeTheGame de la personne : le « sub » de son jeton d'accès (jeton reçu de CTG, non re-vérifié ici). */
export function sujetDuJeton(jeton: string): string | null {
  const charge = jeton.split(".")[1];
  if (!charge) return null;
  try {
    const sub = (JSON.parse(Buffer.from(charge, "base64url").toString("utf8")) as { sub?: unknown }).sub;
    return typeof sub === "string" && /^[0-9a-f-]{36}$/i.test(sub) ? sub : null;
  } catch {
    return null;
  }
}

/** Paramètres de synchroniser_personne : la fin du badge de statut = fin de la cotisation, s'il y en a une. */
export function parametresSynchro(id: string, u: Utilisateur) {
  return {
    p_id: id,
    p_email: u.email,
    p_nom: u.nom ?? null,
    p_profil: u.profil,
    p_fin: u.badges.find((b) => b.id === "adherent")?.expire_le ?? null,
    // Formules cumulables abandonnées le 3/12 (une seule adhésion) : plus aucun profil en plus du profil principal ;
    // le paramètre reste, vide, tant que la fonction de la base l'attend. Rôles tenus par ChangeTheGame (décision 2B du
    // 28/11) : actif et effectif sans portée, comme guild_member_level côté CTG.
    p_profils: [] as string[],
    p_roles: u.badges.filter((b) => (b.id === "actif" || b.id === "effectif") && !b.portee)
      .map((b) => ({ code: b.id, fin: b.expire_le ?? null })),
  };
}

/**
 * En-têtes d'appel. Nouvelle clé secrète Supabase (« sb_secret_… ») : seulement « apikey ».
 * Ancienne clé service_role (un jeton « eyJ… ») : « apikey » et « Authorization ».
 */
export function enTetes(cle: string): Record<string, string> {
  return {
    apikey: cle,
    ...(cle.startsWith("eyJ") ? { authorization: `Bearer ${cle}` } : {}),
    "content-type": "application/json",
  };
}

/**
 * Recopie la personne et son badge de statut dans la base Trois-Tiers.
 * Ne bloque jamais la connexion : une erreur est seulement journalisée.
 */
export async function recopierPersonne(jetonCtg: string, u: Utilisateur, f: typeof fetch = fetch): Promise<boolean> {
  if (!baseConfiguree()) return false;
  const id = sujetDuJeton(jetonCtg);
  if (!id) return false;
  const cle = env("TT_BASE_SERVICE_KEY")!;
  try {
    const r = await f(`${env("TT_BASE_URL")!.replace(/\/$/, "")}/rest/v1/rpc/synchroniser_personne`, {
      method: "POST",
      headers: enTetes(cle),
      body: JSON.stringify(parametresSynchro(id, u)),
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) console.error(`Base Trois-Tiers : recopie refusée (${r.status})`);
    return r.ok;
  } catch (e) {
    console.error("Base Trois-Tiers : recopie impossible :", e instanceof Error ? e.message : e);
    return false;
  }
}

/**
 * Paramètres de recopie de l'adhésion (adhésion simplifiée du 3/12) : badges d'appartenance et qui paie le siège.
 * Un champ inconnu (null chez ChangeTheGame) n'est pas touché dans la base : rien n'est deviné.
 */
export function parametresAdhesion(id: string, u: Pick<Utilisateur, "adhesion" | "appartenances">) {
  const s = u.adhesion?.siege;
  return {
    p_personne: id,
    p_appartenances: u.appartenances
      ? u.appartenances.map((a) => ({
        ctg: a.ctg, id: a.id, nom: a.nom, nature: a.nature ?? null, statut: a.statut, referent: a.referent,
        territoire_id: a.territoire?.id ?? null, territoire_nom: a.territoire?.nom ?? null, depuis: a.depuis ?? null, fin: a.fin ?? null,
      }))
      : null,
    // Adhésion connue : le payeur du siège (une entité ou une personne), ou rien si la personne paie elle-même.
    p_payeur: s
      ? { type: s.paye_par.entite ? "entite" : "personne", ctg: s.paye_par.entite?.ctg ?? null, id: s.paye_par.entite?.id ?? null,
        nom: s.paye_par.nom, destination: s.destination, fin: u.adhesion?.fin ?? null }
      : null,
    p_payeur_connu: Boolean(u.adhesion),
  };
}

/** Recopie les badges d'appartenance et le payeur dans la base Trois-Tiers (ne bloque jamais la connexion). */
export async function recopierAdhesion(jetonCtg: string, u: Utilisateur, f: typeof fetch = fetch): Promise<boolean> {
  if (!baseConfiguree() || (!u.appartenances && !u.adhesion)) return false;
  const id = sujetDuJeton(jetonCtg);
  if (!id) return false;
  try {
    const r = await f(`${env("TT_BASE_URL")!.replace(/\/$/, "")}/rest/v1/rpc/recopier_adhesion`, {
      method: "POST",
      headers: enTetes(env("TT_BASE_SERVICE_KEY")!),
      body: JSON.stringify(parametresAdhesion(id, u)),
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) console.error(`Base Trois-Tiers : recopie de l'adhésion refusée (${r.status})`);
    return r.ok;
  } catch (e) {
    console.error("Base Trois-Tiers : recopie de l'adhésion impossible :", e instanceof Error ? e.message : e);
    return false;
  }
}

/** Un accès accordé sur une quête ChangeTheGame reliée à un projet (guild-member-profile, contrat docs/quetes/visibilite.md). */
export interface AccesQuete { quest_id: string; niveau: "lecture" | "equipe" | "admin"; accorde_par: string | null; accorde_le: string | null; expire_le: string | null }

/**
 * Recopie les accès accordés sur les quêtes CTG comme badges du projet relié (lecture → lecture N3, equipe → équipe,
 * admin → référent·e) ; un accès disparu ou expiré retire le badge. `null` (CTG pas à jour) : rien n'est touché.
 */
export async function recopierAccesQuetes(jetonCtg: string, acces: AccesQuete[] | null | undefined, f: typeof fetch = fetch): Promise<boolean> {
  if (!baseConfiguree() || acces === null || acces === undefined) return false;
  const id = sujetDuJeton(jetonCtg);
  if (!id) return false;
  try {
    const r = await f(`${env("TT_BASE_URL")!.replace(/\/$/, "")}/rest/v1/rpc/recopier_acces_quetes`, {
      method: "POST",
      headers: enTetes(env("TT_BASE_SERVICE_KEY")!),
      body: JSON.stringify({ p_personne: id, p_acces: acces }),
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) console.error(`Base Trois-Tiers : recopie des accès aux quêtes refusée (${r.status})`);
    return r.ok;
  } catch (e) {
    console.error("Base Trois-Tiers : recopie des accès aux quêtes impossible :", e instanceof Error ? e.message : e);
    return false;
  }
}

// ---------------------------------------------------------------------------
// Lot 2 : projets, cycle de vie, candidatures, file de revue — au nom de la personne connectée.
// Le site appelle avec sa clé serveur et passe l'identifiant ChangeTheGame de la personne (p_acteur) ;
// la base vérifie elle-même chaque droit. Une clé serveur ne quitte jamais le serveur.
// ---------------------------------------------------------------------------

export class ErreurBase extends Error {
  constructor(public statut: number, public code: string, message: string) {
    super(message);
  }
  /** Refus de droit (la base a dit non). */
  get refus() {
    return this.code === "42501";
  }
}

// Lectures sans effet : relancées une fois si la base en ligne tarde (réveil, charge passagère).
const LECTURES = new Set(["proposition_projet", "communications_visibles", "opportunites_visibles", "fiches_capitalisation", 
  "projets_visibles", "projets_membre", "equipe_projet", "cadre_projet", "reperes_projet", "activation_quete", "evolutions_projet", "mes_evolutions_a_valider", "nb_evolutions_a_valider", "evolutions_a_valider", "quetes_activees", "pilotes_visibles", "mes_droits", "vue_projet", "apercu_de", "tableau_pilote", "historique_pilote", "affichage_pilote",
  "pilote_projet", "brouillons_a_valider", "taches_projet", "mes_taches", "ma_revue", "quetes_liees", "retours_projet", "retours_pilote", "suppressions_projet", "quete_du_projet", "resume_quete", "mes_quetes", "etat_liaison", "nouvelles_projet", "besoins_du_projet", "peut_decider_propositions", "quetes_a_classer_liste", "nb_quetes_a_classer", "salle_attente_publication", "nb_salle_attente",
]);
const estDelai = (e: unknown) => (e as { name?: string })?.name === "TimeoutError" || (e as { name?: string })?.name === "AbortError";

export async function rpc<T>(fonction: string, params: Record<string, unknown>, f: typeof fetch = fetch): Promise<T> {
  if (!baseConfiguree()) throw new ErreurBase(503, "", "Base Trois-Tiers non configurée");
  const appel = () => f(`${env("TT_BASE_URL")!.replace(/\/$/, "")}/rest/v1/rpc/${fonction}`, {
    method: "POST",
    headers: enTetes(env("TT_BASE_SERVICE_KEY")!),
    body: JSON.stringify(params),
    signal: AbortSignal.timeout(20_000),
  });
  let r: Response;
  try {
    r = await appel();
  } catch (e) {
    if (!LECTURES.has(fonction) || !estDelai(e)) throw e;
    r = await appel();
  }
  const texte = await r.text();
  if (!r.ok) {
    let e: { code?: string; message?: string } = {};
    try {
      e = JSON.parse(texte);
    } catch {
      /* corps non JSON */
    }
    throw new ErreurBase(r.status, e.code ?? "", e.message ?? `HTTP ${r.status}`);
  }
  return (texte ? JSON.parse(texte) : null) as T;
}

/** Lecture simple d'une table de réglages (étapes, types de contenu) : lisibles par tous. */
async function reglage<T>(table: string, colonnes: string): Promise<T[]> {
  if (!baseConfiguree()) return [];
  const r = await fetch(`${env("TT_BASE_URL")!.replace(/\/$/, "")}/rest/v1/${table}?select=${colonnes}`, {
    headers: enTetes(env("TT_BASE_SERVICE_KEY")!),
    signal: AbortSignal.timeout(20_000),
  });
  return r.ok ? ((await r.json()) as T[]) : [];
}

export interface ElementVu { id: string; type: string; forme: string; texte: string; cree_le: string }
export interface DocumentVu { id: string; titre: string; type: string; reference: string }
export interface ProjetVu {
  id: string; niveau: number; nature: string; titre: string; phrase: string | null; theme: string | null;
  territoire: string | null; etape: string | null; sensibilite: string | null; etape_verrouillee: boolean | null;
  elements: ElementVu[]; documents: DocumentVu[];
  resume?: string | null; resume_valide?: boolean | null;
  enjeux?: string | null; enjeux_valide?: boolean | null;
  lead?: { nom: string | null; id: string } | null;
  personnes?: { id: string | null; nom: string; role: string }[] | null;
  provenance?: Provenance | null; en_proposition?: boolean | null; ctg_quete_id?: string | null;
  famille?: { code: string; famille: "socle" | "coordination" | "groupe"; libelle: string; ordre: number } | null;
  /** Classe de quête (perméabilité, étape 4) : mission, structurant, groupe_travail, socle… */
  classe?: { code: string; libelle: string; ordre: number } | null;
  /** Chantier du projet (vitrine, 9/12) : type du handbook et statut (qualifié, en sommeil, clos…). */
  etat_chantier?: { type: string | null; statut: string } | null;
}
export interface Droits {
  niveau: number; gerer: boolean; accorder: boolean; fixer_sensibilite: boolean; valider_diffusion: boolean;
  candidater: boolean; candidature_en_attente: boolean;
  reglages: null | {
    sensibilite: string; titre_public_autorise: boolean; phrase_publique: string | null; validateur_externe: string | null;
    diffusion_validee: boolean; besoins_publics: boolean; etape_verrouillee: boolean;
  };
}
export interface PropositionRevue {
  id: string; type: string; projet_id: string | null; projet: string | null; objet: Record<string, unknown>;
  personne: string | null; personne_email: string | null; justification: string | null; propose_par: string; cree_le: string;
}
export interface Etape { code: string; ordre: number; libelle: string }
export interface TypeContenu { code: string; libelle: string; ordre: number }

export const projetsVisibles = (acteur: string | null) => rpc<ProjetVu[]>("projets_visibles", { p_acteur: acteur });
export const apercuProjet = (projet: string, acteur: string | null) => rpc<ProjetVu | null>("apercu_de", { p_projet: projet, p_acteur: acteur });
export const mesDroits = (projet: string, acteur: string) => rpc<Droits>("mes_droits", { p_projet: projet, p_acteur: acteur });
export const maRevue = (acteur: string) => rpc<PropositionRevue[]>("ma_revue", { p_acteur: acteur });
export const creerProjet = (acteur: string, p: { nature: string; titre: string; theme?: string; territoire?: string }) =>
  rpc<string>("creer_projet", { p_nature: p.nature, p_titre: p.titre, p_theme: p.theme || null, p_territoire: p.territoire || null, p_acteur: acteur });
export const candidater = (acteur: string, projet: string, role: string, message: string) =>
  rpc<string>("candidater", { p_projet: projet, p_role: role, p_message: message, p_acteur: acteur });
export const changerEtape = (acteur: string, projet: string, vers: string, justification: string) =>
  rpc<null>("changer_etape", { p_projet: projet, p_vers: vers, p_justification: justification, p_acteur: acteur });
export const deverrouillerEtape = (acteur: string, projet: string) => rpc<null>("deverrouiller_etape", { p_projet: projet, p_acteur: acteur });
export const reglerDiffusion = (acteur: string, projet: string, r: {
  sensibilite: string; titre_public: boolean; phrase: string; validateur: string; besoins_publics: boolean;
}) => rpc<null>("regler_diffusion", {
  p_projet: projet, p_sensibilite: r.sensibilite, p_titre_public: r.titre_public, p_phrase: r.phrase,
  p_validateur: r.validateur, p_besoins_publics: r.besoins_publics, p_acteur: acteur,
});
export const validerDiffusion = (acteur: string, projet: string, accord: boolean) =>
  rpc<null>("valider_diffusion", { p_projet: projet, p_accord: accord, p_acteur: acteur });
export const deciderRevue = (acteur: string, revue: string, decision: "accepter" | "refuser", motif: string, modification?: Record<string, unknown>) =>
  rpc<string>("decider_revue", { p_revue: revue, p_decision: decision, p_motif: motif || null, p_modification: modification ?? null, p_acteur: acteur });
export const etapes = () => reglage<Etape>("etapes", "code,ordre,libelle");
export const typesContenu = () => reglage<TypeContenu>("types_contenu", "code,libelle,ordre");

export const NATURES: Record<string, string> = {
  mission: "Mission", projet: "Projet", groupe_travail: "Groupe de travail", opportunite: "Opportunité", idee: "Idée",
};
export const SENSIBILITES: Record<string, string> = {
  transparent: "Transparent", semi_sensible: "Semi-sensible (montants, contacts et documents réservés à l'équipe)",
  sensible: "Sensible (invisible hors équipe, sauf titre si autorisé)",
};
export const ROLES_CONTEXTUELS: Record<string, string> = {
  membre_equipe: "Membre d'équipe", referent_mission: "Référent de mission", representant_lieu: "Représentant du lieu bénéficiaire",
  animateur_gt: "Animateur de groupe de travail", expert_externe: "Expert externe",
};

// ---------------------------------------------------------------------------
// Lot 3 (étape 1) : tâches et sous-tâches.
// ---------------------------------------------------------------------------
export interface SousTache { id: string; texte: string; fait: boolean }
export interface Tache {
  id: string; projet_id: string; projet?: string; titre: string; couloir: string | null; debut: string | null; echeance: string | null;
  jalon: boolean; absence: boolean; statut: "a_faire" | "en_cours" | "bloque" | "fait"; notes: string | null;
  responsables: { id: string; nom: string }[]; responsables_alias: string[]; sous_taches: SousTache[]; modifiable?: boolean;
  ref?: string | null; porteur?: string | null; dependances?: string[]; estimation_h?: number | null; source?: { label?: string; url?: string } | null;
  mission?: boolean; famille?: string | null; famille_choisie?: boolean;
  provenance?: Provenance; en_proposition?: boolean; ouverte_contribution?: boolean;
}
export const STATUTS_TACHE: Record<string, string> = { a_faire: "À faire", en_cours: "En cours", bloque: "Bloqué", fait: "Fait" };
export const tachesProjet = (projet: string, acteur: string) => rpc<Tache[]>("taches_projet", { p_projet: projet, p_acteur: acteur });
export const mesTaches = (acteur: string) => rpc<Tache[]>("mes_taches", { p_acteur: acteur });
export const modifierTache = (acteur: string, tache: string, champs: Record<string, unknown>) =>
  rpc<Tache>("modifier_tache", { p_tache: tache, p_champs: champs, p_acteur: acteur });
export const cocherSousTache = (acteur: string, tache: string, sousTache: string, fait: boolean) =>
  rpc<string>("ecrire_sous_tache", { p_tache: tache, p_sous_tache: sousTache, p_texte: null, p_fait: fait, p_acteur: acteur });

// ---------------------------------------------------------------------------
// Pilote natif : tout ce qu'affiche le Pilote d'un projet, et ses actions.
// ---------------------------------------------------------------------------
export interface PersonnePilote { cle: string; nom: string; a_relier?: boolean }
export interface EtatPilote {
  projet: {
    id: string; titre: string; etape: string; theme: string | null; ref: string | null;
    synchro?: boolean; synchro_le?: string | null; parent?: string | null; artefact?: string | null;
  };
  peut_editer: boolean; moi: string; couloirs: { nom: string; porteur?: string }[];
  personnes: PersonnePilote[]; taches: Tache[];
}
export const etatPilote = (projet: string, acteur: string) => rpc<EtatPilote | null>("pilote_projet", { p_projet: projet, p_acteur: acteur });

const UUID = /^[0-9a-f-]{36}$/i;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
/** Champs de tâche acceptés depuis le navigateur (la base revérifie tout). */
export function champsTache(c: Record<string, unknown>): Record<string, unknown> {
  const r: Record<string, unknown> = {};
  if (typeof c.titre === "string") r.titre = c.titre.slice(0, 300);
  if (typeof c.statut === "string" && STATUTS_TACHE[c.statut]) r.statut = c.statut;
  if (typeof c.debut === "string" && DATE.test(c.debut)) r.debut = c.debut;
  if (typeof c.echeance === "string" && DATE.test(c.echeance)) r.echeance = c.echeance;
  if (typeof c.couloir === "string") r.couloir = c.couloir.slice(0, 200);
  if (typeof c.jalon === "boolean") r.jalon = c.jalon;
  if (typeof c.notes === "string") r.notes = c.notes.slice(0, 5000);
  if (Array.isArray(c.responsables)) r.responsables = c.responsables.filter((x) => typeof x === "string" && UUID.test(x)).slice(0, 30);
  if (Array.isArray(c.responsables_alias)) r.responsables_alias = c.responsables_alias.filter((x) => typeof x === "string" && /^[a-z0-9_-]{1,40}$/i.test(x)).slice(0, 30);
  return r;
}

/** Une action du Pilote (envoyée en JSON par la page). Renvoie l'état à jour du Pilote. */
export async function actionPilote(acteur: string, projet: string, a: Record<string, unknown>): Promise<EtatPilote | null> {
  const tache = typeof a.tache === "string" && UUID.test(a.tache) ? a.tache : null;
  const sous = typeof a.sous_tache === "string" && UUID.test(a.sous_tache) ? a.sous_tache : null;
  switch (a.action) {
    case "modifier":
      if (!tache) break;
      await modifierTache(acteur, tache, champsTache((a.champs ?? {}) as Record<string, unknown>));
      break;
    case "creer": {
      const couloir = typeof a.couloir === "string" ? a.couloir.slice(0, 200) : null;
      const porteur = typeof a.porteur === "string" ? a.porteur : "";
      const jour = new Date().toISOString().slice(0, 10);
      const fin = new Date(Date.now() + 14 * 864e5).toISOString().slice(0, 10);
      const id = await rpc<string>("creer_tache", {
        p_projet: projet, p_titre: "Nouvelle tâche", p_debut: jour, p_echeance: fin,
        p_responsables: UUID.test(porteur) ? [porteur] : [], p_couloir: couloir, p_jalon: false, p_acteur: acteur,
      });
      if (porteur.startsWith("alias:")) await modifierTache(acteur, id, { responsables_alias: [porteur.slice(6)] });
      break;
    }
    case "supprimer":
      if (tache) await rpc("supprimer_tache", { p_tache: tache, p_acteur: acteur });
      break;
    case "sous_ajouter":
      if (tache && typeof a.texte === "string" && a.texte.trim())
        await rpc("ecrire_sous_tache", { p_tache: tache, p_sous_tache: null, p_texte: a.texte.trim().slice(0, 300), p_fait: false, p_acteur: acteur });
      break;
    case "sous_cocher":
      if (tache && sous) await cocherSousTache(acteur, tache, sous, a.fait === true);
      break;
    case "sous_supprimer":
      if (tache && sous) await rpc("supprimer_sous_tache", { p_tache: tache, p_sous_tache: sous, p_acteur: acteur });
      break;
  }
  return etatPilote(projet, acteur);
}

// ---------------------------------------------------------------------------
// Pilote à missions (Pilote 3/3) : copie synchronisée de l'artefact, tableau de bord.
// ---------------------------------------------------------------------------
export interface FicheMission {
  type?: string; statut?: string; lieu?: string; referent?: string; alias?: string[]; contexte?: string; demandes?: string;
  prochaines_actions?: string[]; sources?: { date?: string; kind?: string; label?: string; url?: string }[];
  derniere_activite?: string; maj_le?: string;
}
export interface MissionVue {
  id: string; ref: string; titre: string; territoire: string | null; etape: string; fiche: FicheMission;
  taches: number; faites: number; en_cours: number; bloquees: number;
  famille?: string | null; famille_choisie?: boolean;
}
export interface TableauPilote {
  racine: { id: string; titre: string; synchro: boolean; synchro_le: string | null; artefact: string | null; source: string };
  peut_importer: boolean;
  peut_classer?: boolean;
  familles?: { code: string; famille: "socle" | "coordination" | "groupe"; libelle: string }[];
  chantiers: { nom: string; code?: string }[];
  personnes: { code: string; nom: string; relie: boolean; id: string | null }[];
  missions: MissionVue[];
  taches: Tache[];
}
export interface EntreeHistorique {
  ref: string; quand: string | null; genre: "journal" | "proposition"; type: string | null; qui: string | null; resume: string | null;
  tache: string | null; statut: string | null; projet: string; projet_id: string; source?: { label?: string; url?: string } | null;
  /** Détails gardés à l'import : avant / après (journal), extrait, confiance, modification, fusion (propositions)… */
  details?: Record<string, unknown> | null;
}
/** Point inscrit pour la réunion hebdomadaire dans l'artefact (export `hebdo_points`), en lecture. */
export interface PointHebdo {
  id: string; kind: "news" | "deep"; titre: string; detail?: string; theme?: string; tache?: string; mission?: string; qui?: string;
  statut: string; reunion?: string; odj?: string; remis_depuis?: string; cree_le?: string; maj_le?: string; maj_par?: string;
}
/** Compléments d'affichage de la copie du Pilote (migration 20261208120000_pilote_affichage.sql). */
export interface AffichagePilote {
  hebdo: PointHebdo[];
  taches: Record<string, { maj_par?: string; notes_liste?: { id?: string; texte: string; maj_le?: string }[] }>;
  absences: Record<string, { origine?: string; maj_par?: string }>;
}
export interface PiloteVisible { source: string; titre: string; id: string; synchro_le: string | null; missions: number }
export interface BilanImport {
  racine: string; cree: boolean; missions: number; taches: number; sous_taches: number; absences: number; retirees: number;
  /** Contrat de données (docs/pilote/contrat-donnees.md) : version lue (« 0 » = export d'avant le contrat). */
  version?: string; avertissements?: string[]; champs_ignores?: string[]; missions_closes?: number; points_hebdo?: number;
  historique: number; alias_non_relies: string[];
}
export const SOURCE_PILOTE = /^[a-z0-9-]{3,40}$/;
export const pilotesVisibles = (acteur: string) => rpc<PiloteVisible[]>("pilotes_visibles", { p_acteur: acteur });
export const tableauPilote = (source: string, acteur: string) => rpc<TableauPilote | null>("tableau_pilote", { p_source: source, p_acteur: acteur });
export const historiquePilote = (projet: string, acteur: string, limite = 300) =>
  rpc<EntreeHistorique[]>("historique_pilote", { p_projet: projet, p_acteur: acteur, p_limite: limite });
export const affichagePilote = (source: string, acteur: string) =>
  rpc<AffichagePilote | null>("affichage_pilote", { p_source: source, p_acteur: acteur });
export const importerPiloteMissions = (source: string, exportJson: unknown, acteur: string) =>
  rpc<BilanImport>("importer_pilote_missions", { p_source: source, p_export: exportJson, p_acteur: acteur });
export const FAMILLE_PILOTE = /^[a-z0-9-]{3,40}$/;
export const classerPilote = (source: string, type: "tache" | "mission", ref: string, famille: string | null, acteur: string) =>
  rpc<null>("classer_pilote", { p_source: source, p_type: type, p_ref: ref, p_famille: famille, p_acteur: acteur });
/** Familles des tâches et des missions d'un Pilote, avec les identifiants de l'artefact (pour la page du Pilote). */
export function famillesDuTableau(t: TableauPilote) {
  const codeMission = (m: MissionVue) => m.ref.split(":mission:")[1] ?? m.ref;
  return {
    taches: t.taches.filter((x) => !x.absence).map((x) => ({ id: x.ref ?? x.id, famille: x.famille ?? null, choisie: !!x.famille_choisie })),
    missions: t.missions.map((m) => ({ id: codeMission(m), famille: m.famille ?? null, choisie: !!m.famille_choisie })),
  };
}

/** Résumé public d'un projet : écrire (brouillon) ou écrire et valider. */
export const reglerResume = (acteur: string, projet: string, texte: string, valider: boolean) =>
  rpc<null>("regler_resume", { p_projet: projet, p_texte: texte, p_valider: valider, p_acteur: acteur });
/** Enjeux d'un projet (ce qui se joue, opportunité, besoin repéré) : brouillon, ou écrire et valider. */
export const reglerEnjeux = (acteur: string, projet: string, texte: string, valider: boolean) =>
  rpc<null>("regler_enjeux", { p_projet: projet, p_texte: texte, p_valider: valider, p_acteur: acteur });
/** Proposition de résumé et d'enjeux demandée à la tâche planifiée (rangée à part, jamais dans les champs en place). */
export interface PropositionResume {
  resume: string | null; enjeux: string | null; consigne: string | null;
  demandee_le: string | null; redigee_le: string | null; en_attente: boolean;
}
export const propositionProjet = (acteur: string, projet: string) =>
  rpc<PropositionResume | null>("proposition_projet", { p_projet: projet, p_acteur: acteur });
export const demanderProposition = (acteur: string, projet: string, consigne: string) =>
  rpc<null>("demander_proposition", { p_projet: projet, p_consigne: consigne, p_acteur: acteur });
export const ecarterProposition = (acteur: string, projet: string) =>
  rpc<null>("ecarter_proposition", { p_projet: projet, p_acteur: acteur });
/** Lien vers le profil ChangeTheGame d'une personne (même identifiant que sur le site). */
export function profilCtg(id: string, lienGuilde: string): string | null {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  try { return `${new URL(lienGuilde).origin}/users/${id}`; } catch { return null; }
}
export interface Brouillon {
  id: string; titre: string; resume: string | null; enjeux: string | null; resume_valide: boolean; enjeux_valide: boolean;
  famille: string | null; ordre: number | null; lead: { nom: string | null; id: string } | null;
}
/** Projets dont la personne gère la diffusion et qui ont un résumé ou des enjeux à valider (une seule lecture). */
export const brouillonsAValider = (acteur: string) => rpc<Brouillon[]>("brouillons_a_valider", { p_acteur: acteur });
/** Valider plusieurs projets en une seule requête (résumé et enjeux, textes éventuellement corrigés). */
export const validerBrouillons = (acteur: string, lot: { id: string; resume: string; enjeux: string }[]) =>
  rpc<{ valides: string[]; refuses: string[] }>("valider_brouillons", { p_lot: lot, p_acteur: acteur });

// ---------------------------------------------------------------------------
// Projets ↔ quêtes ChangeTheGame, palier 1 (A1) : provenance, tâches ouvertes à contribution.
// ---------------------------------------------------------------------------
export type Provenance = "pilote" | "site" | "ctg" | "agent";
export const PROVENANCES: Record<Provenance, string> = { pilote: "Pilote", site: "Site", ctg: "ChangeTheGame", agent: "Agent (proposition)" };
export const ouvrirContribution = (acteur: string, tache: string, ouverte: boolean) =>
  rpc<null>("ouvrir_contribution", { p_tache: tache, p_ouverte: ouverte, p_acteur: acteur });
export const validerProposition = (acteur: string, type: "projet" | "tache", id: string) =>
  rpc<null>("valider_proposition", { p_type: type, p_id: id, p_acteur: acteur });

// Projets ↔ quêtes CTG, A3 : publication manuelle (le référent propose, la coordination valide et crée la quête).
export interface FaceCtg {
  publiable: boolean; raisons: string[]; audience: "public" | "guilde" | null; titre: string; resume: string | null;
  besoins: string | null; nature: string | null; statut: string | null; etiquettes: string[]; territoires: string[];
  territoire: string | null; territoire_non_relie: string | null; lien_retour: string; ctg_quete_id: string | null;
  publie_le: string | null; validee_le: string | null; proposition_en_attente: boolean;
  peut_proposer?: boolean; coordination?: boolean; id?: string;
  /** Visibilité de la quête déduite du gradient (null = pas de quête) et niveau minimum où la fiche est visible. */
  visibilite?: { mode: "public" } | { mode: "membres"; niveau_minimum: "N2" | "N3" } | null; niveau_fiche?: number | null;
  /** Présentation de la quête (28/11) : titre de quête (« bénéficiaire ou titre · enjeu », 4/12), titre interne, type, taille 1 à 3. */
  titre_projet?: string; type_quete?: TypeQuete; taille?: number; enjeu_court?: string | null;
}
export type TypeQuete = "accompagnement" | "groupe_travail" | "expedition" | "autre";
export const TYPES_QUETE: Record<TypeQuete, string> = {
  accompagnement: "Accompagnement (intervention dans un lieu)", groupe_travail: "Groupe de travail", expedition: "Expédition", autre: "Autre projet",
};
export const reglerPresentationQuete = (acteur: string, projet: string, type: string | null, taille: number | null, enjeuCourt: string) =>
  rpc<{ type: TypeQuete; taille: number; titre: string }>("regler_presentation_quete",
    { p_projet: projet, p_type: type, p_taille: taille, p_enjeu_court: enjeuCourt, p_acteur: acteur });
export const publicationCtg = (projet: string, acteur: string) => rpc<FaceCtg | null>("publication_ctg", { p_projet: projet, p_acteur: acteur });
export const proposerPublicationCtg = (acteur: string, projet: string, message: string) =>
  rpc<string>("proposer_publication_ctg", { p_projet: projet, p_message: message, p_acteur: acteur });
export const enregistrerQueteCtg = (acteur: string, projet: string, adresse: string) =>
  rpc<string | null>("enregistrer_quete_ctg", { p_projet: projet, p_adresse: adresse, p_acteur: acteur });
export const projetsAPublier = (acteur: string) => rpc<FaceCtg[]>("projets_a_publier", { p_acteur: acteur });
/** Adresse d'une quête sur ChangeTheGame (même origine que le lien de la guilde). */
export function adresseQueteCtg(id: string, lienGuilde: string): string | null {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return null;
  try { return `${new URL(lienGuilde).origin}/quests/${id}`; } catch { return null; }
}
/** Paires projet ↔ quête CTG déjà reliées (pour ne pas montrer deux fois la même chose). Serveur seulement. */
export const quetesLiees = () => rpc<{ projet: string; quete: string }[]>("quetes_liees", {});
/** File de liaison des quêtes CTG (coordination, étape A2). */
export interface EtatLiaison {
  liees: { quete: string; projet: string; titre: string; auto?: boolean; synchro_le?: string | null; erreur?: string | null }[];
  ecartees: { quete: string; titre: string | null; motif: string | null; le: string }[];
  projets: { id: string; titre: string; famille: string | null }[];
}
export const etatLiaison = (acteur: string) => rpc<EtatLiaison>("etat_liaison", { p_acteur: acteur });
export const accueillirQueteCtg = (acteur: string, quete: string, titre: string, description: string | null, nature: string | null) =>
  rpc<string>("accueillir_quete_ctg", { p_quete: quete, p_titre: titre, p_description: description, p_nature_ctg: nature, p_acteur: acteur });
export const ecarterQueteCtg = (acteur: string, quete: string, titre: string, motif: string | null, ecarter: boolean) =>
  rpc<null>("ecarter_quete_ctg", { p_quete: quete, p_titre: titre, p_motif: motif, p_ecarter: ecarter, p_acteur: acteur });
/** Publication automatique (palier 2, B1). */
export const enregistrerPublicationAuto = (acteur: string, projet: string, quete: string, empreinte: string) =>
  rpc<null>("enregistrer_publication_auto", { p_projet: projet, p_quete: quete, p_empreinte: empreinte, p_acteur: acteur });
export const facesASynchroniser = () =>
  rpc<{ projet: string; quete: string; empreinte: string | null; face: FaceCtg }[]>("faces_ctg_a_synchroniser", {});
export const noterSynchroCtg = (projet: string, empreinte: string, erreur: string | null) =>
  rpc<null>("noter_synchro_ctg", { p_projet: projet, p_empreinte: empreinte, p_erreur: erreur });
/**
 * Création automatique des quêtes (28/11) : transparent → quête publique (option C) ; semi-sensible validé → quête
 * réservée aux membres ; semi-sensible nouveau → quête brouillon « en attente » (salle d'attente, des deux côtés).
 */
export interface ACreerAuto { projet: string; titre: string; territoire: string | null; face: FaceCtg; attente: string | null; en_attente: boolean }
export const projetsACreerAuto = () => rpc<ACreerAuto[]>("projets_a_creer_auto", {});
export const enregistrerCreationAuto = (projet: string, quete: string, empreinte: string, enAttente: boolean) =>
  rpc<null>("enregistrer_creation_auto", { p_projet: projet, p_quete: quete, p_empreinte: empreinte, p_en_attente: enAttente });
export const appliquerDecisionCtg = (quete: string, decision: "validated" | "private") =>
  rpc<boolean>("appliquer_decision_ctg", { p_quete: quete, p_decision: decision });
export interface SalleAttente {
  en_attente: { projet: string; titre: string; resume: string | null; visibilite: FaceCtg["visibilite"]; famille: string | null; quete: string | null; sur_ctg: boolean }[];
  validees: { projet: string; titre: string; source: string | null; le: string; quete: string | null }[];
  privees: { projet: string; titre: string; le: string }[];
}
export const salleAttente = (acteur: string) => rpc<SalleAttente>("salle_attente_publication", { p_acteur: acteur });
export const nbSalleAttente = (acteur: string) => rpc<number>("nb_salle_attente", { p_acteur: acteur });
export const deciderPublication = (acteur: string, projet: string, decision: "valider" | "garder_prive") =>
  rpc<string>("decider_publication", { p_projet: projet, p_decision: decision, p_acteur: acteur });
export const noterAttentePublication = (projet: string, raison: string) =>
  rpc<null>("noter_attente_publication", { p_projet: projet, p_raison: raison });
/** Palier 2, B5 : quêtes nées sur ChangeTheGame, relevées automatiquement dans la file « à classer ». */
export interface QueteAClasser {
  quete: string; titre: string; description: string | null; nature: string | null; statut: string | null;
  brouillon: boolean; adresse: string | null; reperee_le: string;
}
export const releverQuetesCtg = (quetes: unknown[]) => rpc<number>("relever_quetes_ctg", { p_quetes: quetes });
export const quetesAClasser = (acteur: string) => rpc<QueteAClasser[]>("quetes_a_classer_liste", { p_acteur: acteur });
export const nbQuetesAClasser = (acteur: string) => rpc<number>("nb_quetes_a_classer", { p_acteur: acteur });
/** Palier 2, B4 : besoins du projet, partagés avec la quête dans les deux sens. */
export const CATEGORIES_BESOIN: Record<string, string> = {
  GENERAL: "Général", SKILLS: "Compétences", TOOLS: "Outils, matériel", PLACE: "Lieu", FUNDING: "Financement",
  MENTORSHIP: "Accompagnement", VISIBILITY: "Visibilité", PARTNERSHIPS: "Partenariats", VOLUNTEER: "Bénévoles",
};
export const STATUTS_BESOIN: Record<string, string> = { OPEN: "Ouvert", MET: "Pourvu", CLOSED: "Fermé" };
export interface BesoinProjet {
  id: string; titre: string; description: string | null; categorie: string; statut: string;
  public?: boolean; origine?: "site" | "ctg"; maj_le?: string; sur_ctg?: boolean; ctg_need_id?: string | null; partage?: boolean; propositions_en_attente?: number;
}
export interface BesoinsDuProjet {
  equipe: boolean; peut_ecrire?: boolean; besoins_publics?: boolean; propositions_en_attente?: number; besoins: BesoinProjet[];
}
export const besoinsDuProjet = (projet: string, acteur: string | null) =>
  rpc<BesoinsDuProjet | null>("besoins_du_projet", { p_projet: projet, p_acteur: acteur });
export const ecrireBesoin = (acteur: string, projet: string, besoin: string | null,
  b: { titre?: string; description?: string; categorie?: string; statut?: string; public?: boolean }, retirer = false) =>
  rpc<string>("ecrire_besoin", { p_projet: projet, p_besoin: besoin, p_titre: b.titre ?? null, p_description: b.description ?? null,
    p_categorie: b.categorie ?? null, p_statut: b.statut ?? null, p_public: b.public ?? null, p_retirer: retirer, p_acteur: acteur });
/** Perméabilité, étape 2 (4/12) : ce que la base laisse partir vers la quête d'un projet (null = rien). */
export interface ContenuCtg {
  projet: string; quete: string; classe: string | null; empreinte: string | null;
  taches: { id: string; titre: string; visibilite: "interne" | "ouverte"; statut: "TODO" | "IN_PROGRESS" | "DONE"; echeance: string | null; ordre: number; assignes: string[] }[];
  taches_retirees: string[];
  registre: { profil_id: string; niveau: "suivi" | "contributeur" | "equipe" | "lead"; fin: string | null }[];
  retires: string[];
}
/** Perméabilité, étape 3 : ce qui revient de ChangeTheGame, et jusqu'où on a lu. */
export const curseurCtg = (nom: string) => rpc<string | null>("curseur_ctg", { p_nom: nom });
export const noterCurseurCtg = (nom: string, depuis: string) => rpc<null>("noter_curseur_ctg", { p_nom: nom, p_depuis: depuis });
export const integrerRetoursCtg = (projet: string, quete: string, retours: unknown) =>
  rpc<{ taches: number; nees_sur_ctg: number; heures: number; ignorees: number; evenements: number }>(
    "integrer_retours_ctg", { p_projet: projet, p_quete: quete, p: retours });
/** Perméabilité, étape 4 : résumé des derniers jours d'une quête, filtré par le niveau de la personne. */
export interface EvenementQuete {
  type: "decision" | "nouvelle" | "message" | "reponse" | "tache" | "heures"; titre: string | null; auteur: string | null; quand: string;
  details: { statut?: string; resultat?: string; cloture_le?: string; assignes?: string[] } | null;
}
export interface ResumeQuete {
  quete: string; rang: number; depuis: string; compteurs: Partial<Record<EvenementQuete["type"], number>>;
  heures: number | null; evenements: EvenementQuete[];
}
export const resumeQuete = (projet: string, acteur: string, jours = 7) =>
  rpc<ResumeQuete | null>("resume_quete", { p_projet: projet, p_acteur: acteur, p_jours: jours });
export interface MaQuete {
  projet: string; titre: string; quete: string; classe: string | null; niveau: "suivi" | "contributeur" | "equipe" | "lead";
  nouveautes: number; dernier: string | null;
}
export const mesQuetes = (acteur: string) => rpc<MaQuete[]>("mes_quetes", { p_acteur: acteur });
export const projetsContenuCtg = () => rpc<string[]>("projets_contenu_ctg", {});
export const contenuCtg = (projet: string) => rpc<ContenuCtg | null>("contenu_ctg", { p_projet: projet });
export const noterContenuCtg = (projet: string, empreinte: string, envoyes: string[] | null, taches: string[] | null, erreur: string | null = null) =>
  rpc<null>("noter_contenu_ctg", { p_projet: projet, p_empreinte: empreinte, p_envoyes: envoyes, p_taches: taches, p_erreur: erreur });
export const projetsBesoinsASynchroniser = () => rpc<{ projet: string; quete: string }[]>("projets_besoins_a_synchroniser", {});
export const fusionnerBesoinsCtg = (projet: string, ctg: unknown) =>
  rpc<Record<string, unknown>[]>("fusionner_besoins_ctg", { p_projet: projet, p_ctg: ctg });
export const noterBesoinsPousses = (projet: string, envoyes: unknown, reponse: unknown) =>
  rpc<null>("noter_besoins_pousses", { p_projet: projet, p_envoyes: envoyes, p_reponse: reponse });
export const peutDeciderPropositions = (projet: string, acteur: string) =>
  rpc<{ peut: boolean; quete: string | null } | null>("peut_decider_propositions", { p_projet: projet, p_acteur: acteur });
/** Palier 2, B3 : nouvelles de quête préparées à chaque étape, validées par le référent ou la coordination. */
export interface NouvelleQuete {
  id: string; titre: string; texte: string; statut: "brouillon" | "validee" | "publiee" | "ecartee";
  de: string | null; vers: string | null; cree_le: string; valide_le: string | null; publie_le: string | null;
  erreur: string | null; auto: boolean; peut_regler: boolean;
}
export const nouvellesProjet = (projet: string, acteur: string) =>
  rpc<NouvelleQuete[]>("nouvelles_projet", { p_projet: projet, p_acteur: acteur });
export const reglerNouvelle = (acteur: string, nouvelle: string, decision: "valider" | "ecarter" | "copiee", titre?: string, texte?: string) =>
  rpc<string>("regler_nouvelle", { p_nouvelle: nouvelle, p_decision: decision, p_titre: titre ?? null, p_texte: texte ?? null, p_acteur: acteur });
export const nouvellesAPublier = () =>
  rpc<{ id: string; projet: string; quete: string; titre: string; texte: string; auteur: string | null }[]>("nouvelles_a_publier", {});
export const noterNouvellePubliee = (nouvelle: string, update: string | null, erreur: string | null) =>
  rpc<null>("noter_nouvelle_publiee", { p_nouvelle: nouvelle, p_update: update, p_erreur: erreur });
/** Pilote, étape 4 : retours du site vers l'artefact (la copie reste en lecture seule). */
export type ActionRetour = "statut_tache" | "sous_tache" | "commentaire" | "proposition";
export interface RetourAttente { tache: string | null; action: ActionRetour; valeur: Record<string, unknown> | null; rang: number | null; titre: string | null; transmis: boolean; ecart: string | null }
export const retoursProjet = (projet: string, acteur: string) =>
  rpc<{ peut: boolean; en_attente: RetourAttente[] }>("retours_projet", { p_projet: projet, p_acteur: acteur });
export const envoyerRetour = (acteur: string, projet: string, action: ActionRetour,
  o: { tache?: string; sousTache?: string; valeur?: Record<string, unknown>; texte?: string; titre?: string } = {}) =>
  rpc<string>("retour_pilote", { p_projet: projet, p_action: action, p_tache: o.tache ?? null, p_sous_tache: o.sousTache ?? null,
    p_valeur: o.valeur ?? null, p_texte: o.texte ?? null, p_titre: o.titre ?? null, p_acteur: acteur });
export interface RetourPilote {
  id: string; action: ActionRetour; projet: string; projet_id: string; tache: string | null; tache_ref: string | null; rang: number | null;
  valeur: Record<string, unknown> | null; titre: string | null; texte: string | null; auteur: string | null;
  cree_le: string; transmis_le: string | null; integre_le: string | null; ecart: string | null;
}
export const retoursPilote = (source: string, acteur: string) =>
  rpc<{ dernier_import: string | null; retours: RetourPilote[]; candidatures: number }>("retours_pilote", { p_source: source, p_acteur: acteur });
export const journalRetoursPilote = (source: string, acteur: string) =>
  rpc<Record<string, unknown>>("journal_retours_pilote", { p_source: source, p_acteur: acteur });
/** Ce que l'artefact a supprimé ou fusionné dans un projet (contrat 1.1), pour l'équipe : 60 derniers jours. */
export interface SuppressionPilote {
  type: "tache" | "mission" | "absence"; ref: string; titre: string | null; motif: string | null;
  fusionnee_dans: string | null; fusionnee_dans_titre: string | null; maj_le: string; maj_par: string | null;
}
export const suppressionsProjet = (projet: string, acteur: string) =>
  rpc<SuppressionPilote[]>("suppressions_projet", { p_projet: projet, p_acteur: acteur });
/** Quête reliée à un projet, seulement si la personne a le niveau minimum de la quête (bouton « Rejoindre »). */
export const queteDuProjet = (projet: string, acteur: string | null) =>
  rpc<{ quete: string; mode: "public" | "membres"; niveau_minimum: string } | null>("quete_du_projet", { p_projet: projet, p_acteur: acteur });
/** Changer la nature d'un projet (coordination) : décide de la nature de la quête ChangeTheGame. */
export const changerNature = (acteur: string, projet: string, nature: string) =>
  rpc<null>("changer_nature", { p_projet: projet, p_nature: nature, p_acteur: acteur });

// Formulaires de partage (migration 20261201100000_messages_site.sql) : dépôt par le serveur, boîte de la coordination.
export interface MessageSite {
  id: string; type: "contact" | "evenement" | "tiers_a_tiers" | "ressource"; nom: string; email: string;
  champs: Record<string, string>; membre: boolean; statut: "nouveau" | "en_cours" | "traite" | "ecarte";
  note: string | null; cree_le: string; traite_le: string | null; traite_par: string | null;
}
export const deposerMessage = (type: string, nom: string, email: string, champs: Record<string, string>, acteur: string | null) =>
  rpc<string>("deposer_message", { p_type: type, p_nom: nom, p_email: email, p_champs: champs, p_acteur: acteur });
export const messagesSite = (acteur: string, statut: string | null = null) =>
  rpc<MessageSite[]>("messages_site_liste", { p_acteur: acteur, p_statut: statut });
export const traiterMessage = (acteur: string, id: string, statut: string, note: string | null) =>
  rpc<null>("traiter_message", { p_id: id, p_statut: statut, p_note: note, p_acteur: acteur });
export const nbMessagesNouveaux = (acteur: string) => rpc<number>("nb_messages_nouveaux", { p_acteur: acteur });

// Contrat du Pilote 1.2 (migration 20261201120000_pilote_communications.sql) : communications, opportunités, fiches.
export interface Communication {
  ref: string; titre: string; texte: string | null; resume: string | null; ligne: string | null;
  statut: string; diffusion: "public" | "whatsapp"; publics: string[]; date_prevue: string | null; publie_le: string | null;
  quand: string | null; visuel_url: string | null; lien: string | null; liens: { url: string; label: string }[];
  lieu: { nom: string; url?: string } | null; niveau_min: number;
}
export interface Opportunite {
  ref: string; nom: string; court: string | null; url: string | null; plateforme: string | null;
  type: "appel" | "evenement_externe"; axe: string | null; echeance: string | null; echeance_libelle: string | null;
}
export interface FicheCapitalisation { ref: string; titre: string; resume: string | null; lien: string | null; pdf: string | null; maj_le: string }
export interface BilanCom { communications: number; opportunites: number; fiches: number; retirees: number; communications_non_publiables: number }
export const importerPiloteCom = (source: string, exportJson: unknown, acteur: string | null) =>
  rpc<BilanCom>("importer_pilote_com", { p_source: source, p_export: exportJson, p_acteur: acteur });
export const communicationsVisibles = (acteur: string | null, limite = 20, ligne: string | null = null) =>
  rpc<Communication[]>("communications_visibles", { p_acteur: acteur, p_limite: limite, p_ligne: ligne });
export const opportunitesVisibles = (acteur: string | null) =>
  rpc<{ acces: boolean; ouvertes: number; liste: Opportunite[] }>("opportunites_visibles", { p_acteur: acteur });
export const fichesCapitalisation = () => rpc<FicheCapitalisation[]>("fiches_capitalisation", {});

/** Chantiers, étape 1 du pont : rapprochement des identités (coordination). */
export interface IdentitePersonne {
  source: string; alias: string; libelle: string | null; statut: "a_valider" | "valide" | "sans_compte";
  personne_id: string | null; ctg_user_id: string | null; ctg_nom: string | null;
  candidats: { id: string; nom: string; score: number; raison?: string }[]; motif: string | null; taches: number;
}
export type CibleEntite = "ctg_guild" | "ctg_company" | "space2_lieu" | "ctg_territoire";
export interface IdentiteEntite {
  cle: string; libelle: string; type_entite: "lieu" | "organisation" | "territoire"; statut: "a_valider" | "valide" | "sans_fiche";
  occurrences: { projet: string; titre: string; role: string }[];
  cible: CibleEntite | null; cible_id: string | null; cible_nom: string | null;
  candidats: { cible: CibleEntite; id: string; nom: string; score: number; raison?: string }[];
  motif: string | null; propose_le: string | null;
}
export interface IdentitesARapprocher {
  personnes: IdentitePersonne[]; entites: IdentiteEntite[]; connues: { id: string; nom: string }[];
}
export const identitesARapprocher = (acteur: string) => rpc<IdentitesARapprocher>("identites_a_rapprocher", { p_acteur: acteur });
export const proposerIdentites = (acteur: string,
  personnes: { source: string; alias: string; candidats: unknown[] }[], entites: { cle: string; candidats: unknown[] }[]) =>
  rpc<{ personnes: number; entites: number }>("proposer_identites", { p_personnes: personnes, p_entites: entites, p_acteur: acteur });
export const trancherIdentitePersonne = (acteur: string, source: string, alias: string,
  choix: { ctg_user_id: string; ctg_nom: string | null } | { sans_compte: boolean; motif?: string | null }) =>
  rpc<string>("trancher_identite_personne", {
    p_source: source, p_alias: alias,
    p_ctg_user_id: "ctg_user_id" in choix ? choix.ctg_user_id : null, p_ctg_nom: "ctg_user_id" in choix ? choix.ctg_nom : null,
    p_sans_compte: "sans_compte" in choix ? choix.sans_compte : false, p_motif: "motif" in choix ? choix.motif ?? null : null,
    p_acteur: acteur,
  });
export const trancherIdentiteEntite = (acteur: string, cle: string,
  choix: { cible: CibleEntite; id: string; nom: string | null } | { sans_fiche: boolean; motif?: string | null }) =>
  rpc<string>("trancher_identite_entite", {
    p_cle: cle, p_cible: "cible" in choix ? choix.cible : null, p_cible_id: "cible" in choix ? choix.id : null,
    p_cible_nom: "cible" in choix ? choix.nom : null, p_sans_fiche: "sans_fiche" in choix ? choix.sans_fiche : false,
    p_motif: "motif" in choix ? choix.motif ?? null : null, p_acteur: acteur,
  });

/** Noms cités par un projet (lieu, territoire, organisations) et ce à quoi ils sont reliés (coordination). */
export interface NomCite {
  cle: string; libelle: string; type_entite: IdentiteEntite["type_entite"]; statut: IdentiteEntite["statut"];
  cible: CibleEntite | null; cible_id: string | null; cible_nom: string | null; motif: string | null;
  roles: string[] | null; autres: number;
}
export const nomsDuProjet = (acteur: string, projet: string) =>
  rpc<NomCite[]>("noms_du_projet", { p_projet: projet, p_acteur: acteur });
/** Territoires et lieux reliés d'un projet (serveur seulement : sert à afficher, jamais renvoyé tel quel). */
export interface ReperesDuProjet {
  territoires: { id: string | null; nom: string | null }[];
  lieux: { cible: CibleEntite | null; id: string | null; nom: string | null }[];
}
export const reperesProjet = (projet: string) => rpc<ReperesDuProjet>("reperes_projet", { p_projet: projet });

/** Nommer (ou retirer) le vrai lieu d'une mission, lu dans son titre : il devient un nom à relier (coordination). */
export const citerLieu = (acteur: string, projet: string, nom: string, retirer = false) =>
  rpc<string>("citer_lieu", { p_projet: projet, p_nom: nom, p_retirer: retirer, p_acteur: acteur });

/** Salle d'attente des Champs (étape 1 du parcours Champs → Projets → Quêtes, coordination). */
export type TypeChantier = "gt" | "mission_interne" | "mission_accompagnants" | "socle" | "piste" | "opportunite";
export type NiveauAffichage = "sensible" | "parties_prenantes" | "membres" | "public";
export interface Champ {
  id: string; source: string; titre: string | null; contenu: string | null; lien: string | null; recu_le: string;
  provenance: string | null; origine_id: string | null; auteur: string | null; confiance: number | null;
  suggestion: string | null; suggestion_titre: string | null; mission_existe: boolean | null;
  proposition: { projet_id?: string; famille?: string | null; famille_libelle?: string | null; type?: TypeChantier | null;
    niveau?: NiveauAffichage; territoire?: string | null; ctg_quest_id?: string; nature?: string | null; statut?: string | null;
    brouillon?: boolean } | null;
}
export interface SalleChamps {
  champs: Champ[]; projets: { id: string; titre: string; type: TypeChantier | null }[]; ecartes: number; qualifies: number;
}
export const capterMissionsPilote = (acteur: string) => rpc<number>("capter_missions_pilote", { p_acteur: acteur });
export const salleChamps = (acteur: string) => rpc<SalleChamps>("salle_champs", { p_acteur: acteur });
export const nbChamps = (acteur: string) => rpc<number>("nb_champs", { p_acteur: acteur });
export const qualifierChamp = (acteur: string, signal: string, choix: { titre?: string | null; type?: TypeChantier | null; niveau?: NiveauAffichage | null }) =>
  rpc<string>("qualifier_champ", { p_signal: signal, p_titre: choix.titre ?? null, p_type: choix.type ?? null, p_niveau: choix.niveau ?? null, p_acteur: acteur });
/** Rattacher un champ à un projet existant (`chantier`), ou l'écarter (`null`). */
export const traiterChamp = (acteur: string, signal: string, chantier: string | null) =>
  rpc<null>("traiter_signal", { p_signal: signal, p_chantier: chantier, p_acteur: acteur });
export const reprendreChamp = (acteur: string, signal: string) => rpc<null>("reprendre_champ", { p_signal: signal, p_acteur: acteur });
export const champsEcartes = (acteur: string) => rpc<{ id: string; titre: string | null; le: string }[]>("champs_ecartes", { p_acteur: acteur });
/** Quêtes de la guilde lues chez ChangeTheGame : celles qui ne sont reliées à rien entrent dans la salle des Champs. */
export const capterQuetesCtg = (acteur: string, quetes: { id: string; titre: string; description: string | null; url: string | null;
  nature: string | null; statut: string | null; brouillon: boolean }[]) =>
  rpc<number>("capter_quetes_ctg", { p_quetes: quetes, p_acteur: acteur });
/** Rattacher un champ à un projet (un champ venu de CTG relie aussi sa quête au projet, s'il n'en a pas). */
export const rattacherChamp = (acteur: string, signal: string, chantier: string) =>
  rpc<null>("rattacher_champ", { p_signal: signal, p_chantier: chantier, p_acteur: acteur });
export const creerProjetManuel = (acteur: string, p: { titre: string; type: TypeChantier | null; niveau: NiveauAffichage; synthese: string | null }) =>
  rpc<string>("creer_projet_manuel", { p_titre: p.titre, p_type: p.type, p_niveau: p.niveau, p_synthese: p.synthese, p_acteur: acteur });

/** Types de projet du handbook (décision de PA du 8/12), seul endroit des libellés. */
export const TYPES_PROJET: Record<TypeChantier, string> = {
  gt: "Groupe de travail", mission_interne: "Mission interne", mission_accompagnants: "Mission avec accompagnant·es",
  socle: "Coordination / socle", piste: "Piste", opportunite: "Opportunité",
};
/** Un projet de la liste unique (page Projets) : la vue habituelle, plus son type, et le rôle de la personne dans son équipe. */
export interface ProjetMembre extends ProjetVu {
  type: TypeChantier | null; type_confirme: boolean; role: RoleEquipe | null; chantier: string | null;
  /** Pas de référent désigné (à attribuer par la coordination). */
  sans_referent?: boolean;
}
export type RoleEquipe = "referent" | "partie_prenante";
/** Liste unique des projets. La coordination voit par défaut comme un·e membre ; « vue coordination » montre tout. */
export const projetsMembre = (acteur: string | null, vueCoordination = false) =>
  rpc<ProjetMembre[]>("projets_membre", { p_acteur: acteur, p_vue_coordination: vueCoordination });
export interface EquipeProjet {
  chantier: string; type: TypeChantier | null; type_confirme: boolean; referent_vacant: boolean;
  peut_gerer: boolean; peut_designer_referent: boolean; adhesion: "ouvert" | "sous_validation" | "ferme"; cadre_version: number | null;
  membres: { id: string; nom: string | null; role: RoleEquipe; intention: string | null; ajoute_le: string;
    droit: "edition" | "lecture"; lecture_cadre: boolean; cadre_version: number | null }[];
  candidats: { id: string; nom: string }[] | null;
}
/** Équipe du projet (référent, parties prenantes) : null si la personne n'a pas à la voir ou si le projet n'est pas qualifié. */
export const equipeProjet = (projet: string, acteur: string) => rpc<EquipeProjet | null>("equipe_projet", { p_projet: projet, p_acteur: acteur });
/** Droit d'une partie prenante sur le projet : édition (par défaut) ou lecture. Référent·e ou coordination. */
export const reglerDroitMembre = (acteur: string, projet: string, personne: string, droit: "edition" | "lecture") =>
  rpc<null>("regler_droit_membre", { p_projet: projet, p_personne: personne, p_droit: droit, p_acteur: acteur });
export const reglerTypeProjet = (acteur: string, projet: string, type: TypeChantier) =>
  rpc<null>("regler_type_projet", { p_projet: projet, p_type: type, p_acteur: acteur });
/** Cadre pour rejoindre un projet (note complémentaire au pont, 8/12), selon le rang de la personne sur son chantier. */
export interface CadreProjet {
  chantier: string; rang: number; statut: string; adhesion: "ouvert" | "sous_validation" | "ferme"; quete: string | null; intention_max: number;
  cadre: { version: number; intention: string; publie_le: string; pressenties: string[] | null;
    modalites: import("./cadre").Modalites } | null;
  mon_role: { role: RoleEquipe; intention: string | null; cadre_version: number | null } | null;
  ma_demande: { id: string; statut: "en_attente" | "acceptee" | "refusee" | "retiree"; intention: string } | null;
  demandes: { id: string; personne: string; nom: string | null; intention: string; cadre_version: number; le: string }[] | null;
  en_retard: { nom: string | null; version: number | null }[] | null;
}
export const cadreProjet = (projet: string, acteur: string) => rpc<CadreProjet | null>("cadre_projet", { p_projet: projet, p_acteur: acteur });
/** Activation d'une quête (coordination, 8/12) : tout ce que le projet sait, à relire avant de créer la quête. */
export type VisibiliteActivation = { mode: "public" } | { mode: "membres"; niveau_minimum: "N2" | "N3" } | { mode: "equipe" };
export type NiveauQuete = "lead" | "equipe" | "contributeur" | "suivi";
export interface ActivationQuete {
  projet: string; titre_projet: string; chantier: string | null; type: TypeChantier | null; statut: string | null;
  quete: string | null; active_le: string | null; manques: string[];
  /** Qui ouvre l'écran : la coordination, ou le ou la référent·e du projet (option B du 8/12). */
  par: "coordination" | "referent"; active_par: string | null; active_comme: "coordination" | "referent" | null;
  veto: "suspendue" | "archivee" | null; veto_le: string | null; veto_motif: string | null; veto_par: string | null;
  referent: { id: string; nom: string | null } | null; referent_vacant: boolean;
  face: { titre: string | null; resume: string | null; resume_valide: boolean; nature: string | null; statut: string; etiquettes: string[]; lien_retour: string | null };
  visibilite: VisibiliteActivation; sensibilite: string; classe: string | null;
  cadre: { version: number; intention: string; modalites: import("./cadre").Modalites; publie_le: string; pressenties?: string[] } | null;
  mode_entree?: "ouvert" | "sous_validation" | "ferme" | "validation" | null; cadre_verse_le?: string | null; liens_verses_le?: string | null;
  reperes: ReperesDuProjet | null;
  organisations: { cible: CibleEntite | null; id: string | null; nom: string; role: string | null }[];
  besoins: { id: string; titre: string; description: string | null; categorie: string; public: boolean }[];
  personnes: { id: string; nom: string | null; role: "referent" | "partie_prenante"; droit: "edition" | "lecture"; intention: string | null;
    cadre_version: number | null; cadre_accepte_le?: string | null; informe_le: string | null; niveau: NiveauQuete }[];
}
export const activationQuete = (acteur: string, projet: string) =>
  rpc<ActivationQuete | null>("activation_quete", { p_projet: projet, p_acteur: acteur });
export const enregistrerActivationQuete = (acteur: string, projet: string, quete: string, besoins: string[], personnes: string[]) =>
  rpc<string>("enregistrer_activation_quete", { p_projet: projet, p_quete: quete, p_besoins: besoins, p_personnes: personnes, p_acteur: acteur });
/** Veto de la coordination sur une quête activée (option B du 8/12) ; enregistré après l'appel à ChangeTheGame. */
export const vetoQuete = (acteur: string, projet: string, decision: "suspendre" | "reprendre" | "archiver", motif: string | null) =>
  rpc<{ quete: string; projet: string }>("veto_quete", { p_projet: projet, p_decision: decision, p_motif: motif, p_acteur: acteur });
export interface QueteActivee { projet: string; titre: string; quete: string; active_le: string; active_comme: "coordination" | "referent" | null;
  active_par: string | null; veto: "suspendue" | "archivee" | null; veto_le: string | null }
export const quetesActivees = (acteur: string) => rpc<QueteActivee[]>("quetes_activees", { p_acteur: acteur });
/** Ce qui a été versé dans la quête après coup (« cadre » ou « liens ») : jamais renvoyé ensuite. */
export const noterVersementCtg = (projet: string, quoi: "cadre" | "liens") => rpc<null>("noter_versement_ctg", { p_projet: projet, p_quoi: quoi });
export const coordinationAPrevenir = () => rpc<string[]>("coordination_a_prevenir", {});
/** File « À valider » (8/12, 1B / 2A / 3A) : nouveautés du Pilote sur un projet, validées par le référent ou la coordination. */
export type TypeEvolution = "synthese" | "besoin" | "personne" | "entite" | "tache";
export interface Evolution {
  id: string; type: TypeEvolution; avant: string | null; apres: string; source: string | null; cible: string | null;
  statut: "en_attente" | "validee" | "ecartee" | "perimee"; texte_final: string | null; cree_le: string;
  decide_le: string | null; decide_par: string | null; ctg_envoye_le?: string | null; ctg_erreur?: string | null; commentaires: { auteur: string | null; texte: string; le: string }[];
}
export interface EvolutionsProjet { quete: string | null; en_attente: Evolution[]; decidees: Evolution[] }
export const gesteQuete = (acteur: string, projet: string, type: "mise_a_jour" | "besoin", texte: string) =>
  rpc<string>("geste_quete", { p_projet: projet, p_type: type, p_texte: texte, p_acteur: acteur });
export const noterEvolutionCtg = (evolution: string, erreur: string | null) =>
  rpc<null>("noter_evolution_ctg", { p_evolution: evolution, p_erreur: erreur });
export interface RappelAValider { profil: string; coordination: boolean; projets: { projet: string; titre: string; n: number; types: Partial<Record<TypeEvolution, number>> }[] }
export const rappelsAValider = () => rpc<RappelAValider[]>("rappels_a_valider", {});
export const evolutionsProjet = (projet: string, acteur: string) =>
  rpc<EvolutionsProjet | null>("evolutions_projet", { p_projet: projet, p_acteur: acteur });
/** Ce que renvoie une décision : de quoi faire le geste vers la quête (quete renseignée seulement si validé et quête activée). */
export interface DecisionEvolution { type: TypeEvolution; projet: string; texte: string; besoin: string | null; cible: string | null; quete: string | null }
export const deciderEvolution = (acteur: string, evolution: string, decision: "valider" | "ecarter", texte: string | null) =>
  rpc<DecisionEvolution>("decider_evolution", { p_evolution: evolution, p_decision: decision, p_texte: texte, p_acteur: acteur });
export const commenterEvolution = (acteur: string, evolution: string, texte: string) =>
  rpc<string>("commenter_evolution", { p_evolution: evolution, p_texte: texte, p_acteur: acteur });
export const mesEvolutionsAValider = (acteur: string) =>
  rpc<{ projet: string; titre: string; n: number }[]>("mes_evolutions_a_valider", { p_acteur: acteur });
export const nbEvolutionsAValider = (acteur: string) => rpc<number>("nb_evolutions_a_valider", { p_acteur: acteur });
export const evolutionsAValider = (acteur: string) =>
  rpc<{ projet: string; titre: string; n: number; types: Partial<Record<TypeEvolution, number>>; referent: string | null }[]>("evolutions_a_valider", { p_acteur: acteur });
/** Après chaque import du Pilote (serveur) : nouveautés → propositions. Ne jette jamais. */
export async function capterEvolutionsPilote(): Promise<number> {
  try { return await rpc<number>("capter_evolutions_pilote", {}); }
  catch (e) { console.error("Pilote (évolutions à valider) :", e); return 0; }
}
export const publierCadre = (acteur: string, chantier: string, intention: string, modalites: Record<string, string>, pressenties: string[]) =>
  rpc<number>("publier_cadre", { p_chantier: chantier, p_intention: intention, p_modalites: modalites, p_pressenties: pressenties, p_acteur: acteur });
export const rejoindreChantier = (acteur: string, chantier: string, version: number, modalitesAcceptees: boolean, intention: string) =>
  rpc<"acceptee" | "en_attente" | "deja_membre">("rejoindre_chantier", {
    p_chantier: chantier, p_cadre_version: version, p_modalites_acceptees: modalitesAcceptees, p_intention: intention, p_acteur: acteur });
export const deciderDemande = (acteur: string, demande: string, accepter: boolean) =>
  rpc<null>("decider_demande", { p_demande: demande, p_accepter: accepter, p_acteur: acteur });
export const accepterCadre = (acteur: string, chantier: string, version: number, intention: string | null) =>
  rpc<null>("accepter_cadre", { p_chantier: chantier, p_cadre_version: version, p_intention: intention, p_acteur: acteur });
export const modifierIntention = (acteur: string, chantier: string, intention: string) =>
  rpc<null>("modifier_intention", { p_chantier: chantier, p_intention: intention, p_acteur: acteur });
/** Espace coordination : toutes les demandes pour rejoindre en attente, et les membres qui n'ont pas accepté le dernier cadre. */
export interface TableauRejoindre {
  demandes: { id: string; chantier: string; projet: string | null; titre: string; nom: string | null; intention: string; le: string }[];
  cadre_non_accepte: { chantier: string; projet: string | null; titre: string; nom: string | null; droit: "edition" | "lecture";
    version_acceptee: number | null; version_actuelle: number }[];
}
export const tableauRejoindre = (acteur: string) => rpc<TableauRejoindre>("tableau_rejoindre", { p_acteur: acteur });
/** Demandes en attente sur les projets dont la personne est référente (accueil de l'espace membre). */
export interface DemandeATraiter { id: string; projet: string | null; titre: string; nom: string | null; intention: string; le: string }
export const mesDemandesATraiter = (acteur: string) => rpc<DemandeATraiter[]>("mes_demandes_a_traiter", { p_acteur: acteur });
export const nbDemandesRejoindre = (acteur: string) => rpc<number>("nb_demandes_rejoindre", { p_acteur: acteur });
export const reglerAdhesionChantier = (acteur: string, chantier: string, adhesion: "ouvert" | "sous_validation" | "ferme") =>
  rpc<null>("regler_adhesion_chantier", { p_chantier: chantier, p_adhesion: adhesion, p_acteur: acteur });
/** role : referent, partie_prenante, vacant (« vacant, coordination ») ou null pour retirer la personne. */
export const designerEquipeProjet = (acteur: string, projet: string, personne: string | null, role: RoleEquipe | "vacant" | null) =>
  rpc<null>("designer_equipe_projet", { p_projet: projet, p_personne: personne, p_role: role, p_acteur: acteur });
/** Proposer un projet (membres qui cotisent) : la proposition entre dans la salle d'attente des Champs. */
export const proposerChamp = (acteur: string, p: { titre: string; type: TypeChantier | null; contenu: string | null; territoire: string | null }) =>
  rpc<string>("proposer_champ", { p_titre: p.titre, p_type: p.type, p_contenu: p.contenu, p_territoire: p.territoire, p_acteur: acteur });
export interface MaProposition {
  id: string; titre: string; type: TypeChantier | null; le: string; statut: "en_attente" | "rattache" | "ecarte";
  traite_le: string | null; projet: string | null; devenue_projet: boolean;
}
export const mesPropositions = (acteur: string) => rpc<MaProposition[]>("mes_propositions", { p_acteur: acteur });
