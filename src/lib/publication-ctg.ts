/**
 * Publication automatique des projets en quêtes ChangeTheGame (palier 2, B1 ; décision de PA du 26/11 : écriture
 * « mixte », interrupteur fermé jusqu'à la convention Trois-Tiers × ChangeTheGame).
 *
 * - Création : au nom de la personne de la coordination (son jeton CTG) + clé du site → fonction CTG guild-quest-sync.
 * - Mises à jour : le serveur relit régulièrement la face de chaque projet relié automatiquement et ne l'envoie que si
 *   elle a changé ; une face qui n'est plus publique retire la quête (rien du projet n'est envoyé).
 *
 * Interrupteur : CTG_PUBLICATION_AUTO=true et CTG_SITE_SYNC_KEY (la même clé que SITE_SYNC_KEY côté CTG).
 */
import { createHash } from "node:crypto";
import { ctgConfiguree, urlFonctionsCtg } from "./ctg";
import { baseConfiguree, facesASynchroniser, fusionnerBesoinsCtg, noterBesoinsPousses, noterNouvellePubliee, noterSynchroCtg, nouvellesAPublier,
  projetsBesoinsASynchroniser, releverQuetesCtg, projetsACreerAuto, enregistrerCreationAuto, appliquerDecisionCtg,
  noterAttentePublication, projetsContenuCtg, contenuCtg, noterContenuCtg, curseurCtg, noterCurseurCtg, integrerRetoursCtg, type ACreerAuto, type ContenuCtg, type FaceCtg } from "./base";
import { quetesProches, type QueteCtg } from "./quetes-ctg";
import { noterEvolutionCtg, rappelsAValider, type DecisionEvolution, type RappelAValider } from "./base";
import { estBacASable } from "./bac-a-sable";

const env = (k: string) => { const v = import.meta.env?.[k] ?? process.env[k]; return v === undefined || v === "" ? undefined : String(v); };

// Jamais dans le bac à sable (docs/pilote/bac-a-sable.md), même si c'est réglé.
export const publicationAutoActive = () => !estBacASable() &&
  // Vite peut lire « true » comme un booléen : on compare le texte.
  String(env("CTG_PUBLICATION_AUTO")) === "true" && (env("CTG_SITE_SYNC_KEY")?.length ?? 0) >= 32 && ctgConfiguree() && baseConfiguree();

/**
 * Visibilité de la quête, déduite par la base du gradient du site (docs/quetes/visibilite.md) : public, ou réservée
 * aux membres à partir de N2 ou N3 ; null = pas de quête (projet sensible ou réservé à l'équipe). Jamais « cache ».
 */
export type Visibilite = { mode: "public" } | { mode: "membres"; niveau_minimum: "N2" | "N3" };
export const visibiliteDe = (f: FaceCtg | null | undefined): Visibilite | null => (f?.visibilite as Visibilite | null | undefined) ?? null;

/**
 * Une face peut devenir (ou rester) une quête : publiable et avec une visibilité. Une quête réservée aux membres
 * n'est publiée que si ChangeTheGame a confirmé que sa base empêche vraiment de la lire (`protegee`).
 */
export const publiableAuto = (f: FaceCtg | null | undefined, protegee = false) => {
  const v = visibiliteDe(f);
  return Boolean(f?.publiable && v && (v.mode === "public" || protegee));
};
/** Projet qui deviendrait une quête réservée, en attente de la protection de ChangeTheGame. */
export const attendProtection = (f: FaceCtg | null | undefined, protegee: boolean) =>
  Boolean(f?.publiable && visibiliteDe(f)?.mode === "membres" && !protegee);

/** Ce qui part chez CTG, et rien d'autre. */
export function faceEnvoyee(f: FaceCtg) {
  return {
    titre: f.titre, resume: f.resume, besoins: f.besoins, nature: f.nature, statut: f.statut,
    etiquettes: f.etiquettes ?? [], lien_retour: f.lien_retour, audience: f.audience,
  };
}
/** Empreinte de ce qui serait envoyé, visibilité comprise (« retrait » quand le projet ne doit plus être une quête). */
export const empreinte = (f: FaceCtg) =>
  // Non validée (salle d'attente, gardée privée) : la quête reste brouillon côté CTG.
  f?.publiable && visibiliteDe(f) && f.validee_le
    ? createHash("sha256").update(JSON.stringify({ ...faceEnvoyee(f), visibilite: visibiliteDe(f) })).digest("hex").slice(0, 32)
    : "retrait";

export class ErreurPublication extends Error {
  constructor(public statut: number, message: string, public code?: string) { super(message); }
}

/** Dernière valeur lue de « visibilite_appliquee_par_la_base » (relue dans chaque réponse de guild-quest-sync). */
let protection: { valeur: boolean; le: number } | null = null;
export const derniereProtection = () => protection?.valeur ?? null;
/** Pour les tests : oublier la dernière protection lue. */
export const oublierProtection = () => { protection = null; };

type Reponse = { quest_id?: string; update_id?: string; besoins?: unknown[]; propositions?: unknown[]; [k: string]: unknown };
async function appeler(corps: Record<string, unknown>, jeton?: string, f: typeof fetch = fetch): Promise<Reponse> {
  const r = await f(`${urlFonctionsCtg()}/guild-quest-sync`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-site-key": env("CTG_SITE_SYNC_KEY") ?? "",
      ...(jeton ? { authorization: `Bearer ${jeton}` } : {}),
    },
    body: JSON.stringify(corps),
    signal: AbortSignal.timeout(15000),
  });
  const d = (await r.json().catch(() => null)) as
    (Reponse & { error?: string; detail?: string; visibilite_appliquee_par_la_base?: boolean }) | null;
  if (typeof d?.visibilite_appliquee_par_la_base === "boolean") protection = { valeur: d.visibilite_appliquee_par_la_base, le: Date.now() };
  if (r.status === 422 && d?.error === "visibility_not_enforced") {
    throw new ErreurPublication(422, "ChangeTheGame ne protège pas encore les quêtes réservées aux membres : rien n'a été publié.", "visibility_not_enforced");
  }
  if (r.status === 400 && d?.error === "invalid_visibility") {
    throw new ErreurPublication(400, `Visibilité refusée par ChangeTheGame : ${d.detail ?? ""}`, "invalid_visibility");
  }
  if (!r.ok || (!["status", "news", "guild_quests", "changes", "notify", "cadre_push", "liens_push"].includes(String(corps.action)) && !d?.quest_id)) {
    throw new ErreurPublication(r.status, d?.detail ?? d?.error ?? `CTG ${r.status}`, d?.error);
  }
  return d ?? {};
}

/** ChangeTheGame applique-t-il la visibilité des quêtes dans sa base ? (mesuré par CTG à chaque appel ; gardé 5 min) */
export async function protectionCtg(fx: typeof fetch = fetch): Promise<boolean> {
  if (protection && Date.now() - protection.le < 5 * 60_000) return protection.valeur;
  try {
    await appeler({ action: "status" }, undefined, fx);
  } catch (e) {
    console.error("Protection des quêtes CTG :", e);
    return false;
  }
  return protection?.valeur ?? false;
}

/** Crée la quête au nom de la personne. Renvoie l'identifiant de la quête (celle qui existe déjà si le projet en a une). */
export async function publierSurCtg(jeton: string, projet: string, f: FaceCtg, fx: typeof fetch = fetch): Promise<string> {
  const v = visibiliteDe(f);
  if (!f?.publiable || !v) throw new ErreurPublication(422, "Ce projet ne peut pas devenir une quête (sensible ou réservé à l'équipe).");
  // Garde-fou : une quête réservée n'est envoyée qu'après avoir lu la protection de CTG.
  if (v.mode === "membres" && !(await protectionCtg(fx))) {
    throw new ErreurPublication(422, "ChangeTheGame ne protège pas encore les quêtes réservées aux membres : rien n'a été publié.", "visibility_not_enforced");
  }
  const r = await appeler({ action: "create", projet_id: projet, face: faceEnvoyee(f), visibilite: v }, jeton, fx);
  return r.quest_id!;
}

/** Envoie les faces qui ont changé depuis le dernier envoi. Renvoie le bilan. */
export async function synchroniserQuetes(fx: typeof fetch = fetch): Promise<{ envoyees: number; inchangees: number; erreurs: number; en_attente: number }> {
  const bilan = { envoyees: 0, inchangees: 0, erreurs: 0, en_attente: 0 };
  if (!publicationAutoActive()) return bilan;
  const faces = await facesASynchroniser();
  const protegee = faces.some(({ face }) => visibiliteDe(face)?.mode === "membres") ? await protectionCtg(fx) : false;
  for (const { projet, quete, empreinte: avant, face } of faces) {
    if (!face) continue;
    const e = empreinte(face);
    if (e === avant) { bilan.inchangees++; continue; }
    const v = visibiliteDe(face);
    // Réservée aux membres mais CTG ne le garantit pas encore : on n'envoie rien, on le signale.
    if (face.publiable && face.validee_le && v?.mode === "membres" && !protegee) {
      await noterSynchroCtg(projet, avant ?? "", "en attente : ChangeTheGame ne protège pas encore les quêtes réservées").catch(() => {});
      bilan.en_attente++;
      continue;
    }
    try {
      await appeler(face.publiable && v && face.validee_le
        ? { action: "update", projet_id: projet, quest_id: quete, face: faceEnvoyee(face), visibilite: v, validee: true }
        : { action: "withdraw", projet_id: projet, quest_id: quete, prive: !face.validee_le }, undefined, fx);
      await noterSynchroCtg(projet, e, null);
      bilan.envoyees++;
    } catch (err) {
      await noterSynchroCtg(projet, e, err instanceof Error ? err.message : String(err)).catch(() => {});
      bilan.erreurs++;
    }
  }
  return bilan;
}

/**
 * Palier 2, B3 : envoie les nouvelles validées (une étape du projet, texte relu par le référent) sur leur quête.
 * CTG ne publie qu'une fois chaque nouvelle (son identifiant du site) ; l'auteur est la personne qui l'a validée.
 */
export async function publierNouvelles(fx: typeof fetch = fetch): Promise<{ envoyees: number; erreurs: number }> {
  const bilan = { envoyees: 0, erreurs: 0 };
  if (!publicationAutoActive()) return bilan;
  for (const n of await nouvellesAPublier()) {
    try {
      const r = await appeler({ action: "news", projet_id: n.projet, quest_id: n.quete,
        nouvelle: { id: n.id, titre: n.titre, texte: n.texte }, ...(n.auteur ? { auteur: n.auteur } : {}) }, undefined, fx);
      await noterNouvellePubliee(n.id, r.update_id ?? null, null);
      bilan.envoyees++;
    } catch (err) {
      await noterNouvellePubliee(n.id, null, err instanceof Error ? err.message : String(err)).catch(() => {});
      bilan.erreurs++;
    }
  }
  return bilan;
}

/**
 * Palier 2, B4 : besoins d'un projet ↔ besoins de sa quête. On lit ceux de CTG, la base fusionne (la dernière
 * modification l'emporte ; un besoin né sur CTG est repris), puis on envoie à CTG ce que la base a retenu.
 */
export async function synchroniserBesoinsProjet(projet: string, quete: string, fx: typeof fetch = fetch): Promise<number> {
  const ctg = await appeler({ action: "needs", projet_id: projet, quest_id: quete }, undefined, fx);
  const envoi = await fusionnerBesoinsCtg(projet, ctg);
  if (!envoi.length) return 0;
  const r = await appeler({ action: "needs_push", projet_id: projet, quest_id: quete, besoins: envoi }, undefined, fx);
  await noterBesoinsPousses(projet, envoi, r.besoins ?? []);
  return envoi.length;
}
export async function synchroniserBesoins(fx: typeof fetch = fetch): Promise<{ envoyes: number; erreurs: number }> {
  const bilan = { envoyes: 0, erreurs: 0 };
  if (!publicationAutoActive()) return bilan;
  for (const { projet, quete } of await projetsBesoinsASynchroniser()) {
    try { bilan.envoyes += await synchroniserBesoinsProjet(projet, quete, fx); }
    catch (e) { console.error(`Besoins CTG (${projet}) :`, e); bilan.erreurs++; }
  }
  return bilan;
}

/** Proposition d'aide faite sur CTG, lue en direct pour le référent : jamais enregistrée par le site. */
export interface PropositionAide {
  id: string; need_id: string | null; titre: string; description: string | null; nom: string | null; profil_id: string | null;
  demande_credits: number; demande_euros: number; cree_le: string;
}
export async function propositionsAide(projet: string, quete: string, fx: typeof fetch = fetch): Promise<PropositionAide[]> {
  if (!publicationAutoActive()) return [];
  return ((await appeler({ action: "proposals", projet_id: projet, quest_id: quete }, undefined, fx)).propositions ?? []) as PropositionAide[];
}
/**
 * Accepter ou refuser sur CTG, par la même fonction que l'écran de la quête (decide_quest_proposal : crédits demandés
 * versés, XP, notification ; euros réglés à part), puis relire les compteurs.
 */
export async function deciderProposition(projet: string, quete: string, proposition: string, decision: "accept" | "reject",
  auteur: string, fx: typeof fetch = fetch) {
  if (!publicationAutoActive()) throw new ErreurPublication(503, "La liaison automatique avec ChangeTheGame n'est pas ouverte.");
  const r = await appeler({ action: "proposal_decide", projet_id: projet, quest_id: quete, proposal_id: proposition, decision, auteur }, undefined, fx);
  await synchroniserBesoinsProjet(projet, quete, fx).catch((e) => console.error("Besoins CTG :", e));
  return r;
}

/**
 * Palier 2, B5 : relève les quêtes de la guilde (clé du site) et range dans la file « à classer » celles qui ne sont
 * reliées à aucun projet ni écartées. Rien n'est adopté : la coordination décide (/membre/quetes/liaison).
 * Renvoie le nombre de quêtes nouvellement repérées.
 */
export async function releverQuetesAClasser(fx: typeof fetch = fetch): Promise<number> {
  if (!publicationAutoActive()) return 0;
  const r = await appeler({ action: "guild_quests" }, undefined, fx);
  if (!Array.isArray(r.quests)) throw new ErreurPublication(502, "Réponse inattendue de ChangeTheGame (guild_quests).");
  // Salle d'attente : une décision prise sur ChangeTheGame (onglet Travail) est reprise par la base (sans effet si
  // la mission n'est plus en attente).
  for (const q of r.quests as { id: string; projet_id?: string | null; decision?: string | null }[]) {
    if (q.projet_id && (q.decision === "validated" || q.decision === "private")) {
      await appliquerDecisionCtg(q.id, q.decision).catch((e) => console.error("Décision CTG :", e));
    }
  }
  return releverQuetesCtg(r.quests);
}

/**
 * Création automatique des quêtes (décisions de PA du 28/11), clé du site (action CTG create_auto) :
 *  - transparent → quête publique (option C) ;
 *  - semi-sensible validé par la coordination → quête réservée aux membres ;
 *  - semi-sensible nouveau → quête BROUILLON en attente, notifiée aux admins sur CTG (salle d'attente des deux côtés).
 * Une quête réservée n'est créée que si CTG protège vraiment la visibilité. Anti-doublon : si une quête libre de la
 * guilde ressemble au projet (score ≥ 0,5), rien n'est créé ; le projet attend la coordination (/membre/quetes/a-publier).
 */
export const SEUIL_DOUBLON = 0.5;
// Abandonné le 8/12 (process des chantiers : « le Pilote capte, les humains décident ») : une quête ne naît plus que
// d'une activation explicite par le référent ou la coordination. ChangeTheGame répond 410 à create_auto (changethegame#93).
// Le site n'appelle donc plus create_auto, même si CTG_PUBLICATION_AUTO est ouvert.
export async function publierAuto(_a: ACreerAuto, _fx: typeof fetch = fetch): Promise<string> {
  throw new ErreurPublication(410, "La création automatique des quêtes est abandonnée (8/12) : une quête naît d'une activation.");
}
export async function publierAutomatiques(_fx: typeof fetch = fetch): Promise<{ publiees: number; en_attente: number; erreurs: number }> {
  return { publiees: 0, en_attente: 0, erreurs: 0 };
}

/** Empreinte de ce qui part vers la quête (classe, tâches, registre, retraits). */
export const empreinteContenu = (c: ContenuCtg) =>
  createHash("sha256").update(JSON.stringify([c.classe, c.taches, c.taches_retirees, c.registre, c.retires])).digest("hex").slice(0, 32);

/**
 * Perméabilité, étape 3 (décision de PA du 4/12) : ce qui a bougé sur les quêtes reliées depuis la dernière lecture
 * (tâches prises ou cochées, heures, décisions, nouvelles, messages) entre dans la base AVANT tout envoi : sinon l'envoi
 * suivant défairait sur ChangeTheGame ce qui vient d'y être fait. Le curseur n'avance que si la lecture a réussi.
 */
export async function releverRetours(fx: typeof fetch = fetch): Promise<{ quetes: number; erreurs: number }> {
  const bilan = { quetes: 0, erreurs: 0 };
  if (!publicationAutoActive()) return bilan;
  const debut = new Date();
  const plusTot = debut.getTime() - 91 * 86400_000;    // CTG ne remonte pas au-delà de 92 jours
  const lu = await curseurCtg("retours");
  const depuis = new Date(Math.max(plusTot, lu ? Date.parse(lu) : debut.getTime() - 7 * 86400_000)).toISOString();
  const r = await appeler({ action: "changes", depuis }, undefined, fx) as { quetes?: { projet_id?: string | null; quest_id?: string }[] };
  for (const q of r.quetes ?? []) {
    if (!q.projet_id || !q.quest_id) continue;
    try { await integrerRetoursCtg(q.projet_id, q.quest_id, q); bilan.quetes++; }
    catch (e) { bilan.erreurs++; console.error(`Retours CTG (${q.projet_id}) :`, e); }
  }
  // Une quête en erreur est relue au tour suivant (tout est idempotent côté base).
  if (!bilan.erreurs) await noterCurseurCtg("retours", debut.toISOString());
  return bilan;
}

/**
 * Perméabilité, étape 2 (décision de PA du 4/12) : classe, tâches et registre de chaque projet relié à une quête,
 * envoyés seulement s'ils ont changé. La base décide de ce qui peut partir (contenu_ctg : jamais un projet dont la face
 * ne peut pas être une quête, jamais les notes, rien de ce qui vient de ChangeTheGame).
 */
export async function envoyerContenus(fx: typeof fetch = fetch): Promise<{ envoyes: number; inchanges: number; erreurs: number }> {
  const bilan = { envoyes: 0, inchanges: 0, erreurs: 0 };
  if (!publicationAutoActive()) return bilan;
  for (const projet of await projetsContenuCtg()) {
    const c = await contenuCtg(projet).catch(() => null);
    if (!c) continue;
    const e = empreinteContenu(c);
    if (e === c.empreinte) { bilan.inchanges++; continue; }
    try {
      const commun = { projet_id: c.projet, quest_id: c.quete };
      // Contrat de guild-quest-sync (changethegame, main) : une tâche retirée est signalée par `supprime` ; une personne
      // sortie du registre, par `niveau: null` ; la classe part avec le registre.
      const taches = [...c.taches, ...c.taches_retirees.map((id) => ({ id, supprime: true }))];
      await appeler({ action: "tasks_push", ...commun, taches }, undefined, fx);
      const personnes = [...c.registre, ...c.retires.map((profil_id) => ({ profil_id, niveau: null }))];
      await appeler({ action: "register_push", ...commun, personnes, classe: c.classe }, undefined, fx);
      await noterContenuCtg(c.projet, e, c.registre.map((r) => r.profil_id), c.taches.map((t) => t.id));
      bilan.envoyes++;
    } catch (err) {
      await noterContenuCtg(c.projet, e, null, null, err instanceof Error ? err.message : String(err)).catch(() => {});
      bilan.erreurs++;
    }
  }
  return bilan;
}

export function demarrerSynchroQuetes() {
  const g = globalThis as { __synchroQuetes?: boolean };
  if (g.__synchroQuetes || !publicationAutoActive()) return;
  g.__synchroQuetes = true;
  const minutes = Math.max(5, Number(env("CTG_SYNCHRO_MIN") ?? 15) || 15);
  // Chaque étape a sa chance même si la précédente échoue. Les nouvelles après les faces : une quête retirée ne reçoit
  // plus rien (nouvelles_a_publier vérifie la visibilité).
  const etape = async <T>(nom: string, f: () => Promise<T>, bilan: (r: T) => string | null) => {
    try { const m = bilan(await f()); if (m) console.log(`${nom} : ${m}`); }
    catch (e) { console.error(`${nom} :`, e); }
  };
  const tour = async () => {
    // Décisions prises sur ChangeTheGame d'abord : une validation faite là-bas n'est jamais défaite par la synchro.
    await etape("Quêtes CTG", () => releverQuetesAClasser(), (n) => n ? `${n} nouvelle(s) à classer.` : null);
    await etape("Synchro quêtes CTG", () => synchroniserQuetes(), (b) => b.envoyees || b.erreurs ? `${b.envoyees} envoyée(s), ${b.erreurs} erreur(s).` : null);
    await etape("Nouvelles de quête CTG", () => publierNouvelles(), (b) => b.envoyees || b.erreurs ? `${b.envoyees} publiée(s), ${b.erreurs} erreur(s).` : null);
    // Les retours d'abord ; s'ils n'ont pas pu être lus, rien n'est envoyé ce tour-ci (rien ne serait défait sur CTG).
    let retoursLus = false;
    await etape("Retours CTG", async () => { const b = await releverRetours(); retoursLus = !b.erreurs; return b; },
      (b) => b.quetes || b.erreurs ? `${b.quetes} quête(s) relue(s), ${b.erreurs} erreur(s).` : null);
    if (retoursLus) await etape("Tâches et registre CTG", () => envoyerContenus(),
      (b) => b.envoyes || b.erreurs ? `${b.envoyes} projet(s) envoyé(s), ${b.erreurs} erreur(s).` : null);
    await etape("Besoins CTG", () => synchroniserBesoins(), (b) => b.envoyes || b.erreurs ? `${b.envoyes} envoyé(s), ${b.erreurs} erreur(s).` : null);
  };
  setTimeout(tour, 45_000).unref?.();
  setInterval(tour, minutes * 60_000).unref?.();
  console.log(`Synchro quêtes CTG : faces relues toutes les ${minutes} minutes.`);
}

/*
 * Activation d'une quête par la coordination (décision de PA du 8/12, soir : création réelle réservée à la coordination).
 * Indépendante de CTG_PUBLICATION_AUTO, qui reste fermé : rien d'automatique, une création à la fois, relue sur l'écran
 * pré-rempli (le « pont intermédiaire »), au nom de la personne (admin de la guilde). Il suffit de la clé du site.
 */
export const activationOuverte = () => !estBacASable() && (env("CTG_SITE_SYNC_KEY")?.length ?? 0) >= 32 && ctgConfiguree() && baseConfiguree();

export interface FaceActivation {
  titre: string; resume: string; nature: "IDEA" | "PROJECT" | "MISSION"; statut: "OPEN" | "ACTIVE";
  etiquettes: string[]; lien_retour: string;
}
export type VisibiliteQuete = { mode: "public" } | { mode: "membres"; niveau_minimum: "N2" | "N3" } | { mode: "equipe" };
/** Ordre d'ouverture : on peut choisir plus fermé que ce que permet le gradient, jamais plus ouvert. */
export const OUVERTURE: Record<string, number> = { public: 3, "membres:N2": 2, "membres:N3": 1, equipe: 0 };
export const cleVisibilite = (v: VisibiliteQuete) => (v.mode === "membres" ? `membres:${v.niveau_minimum}` : v.mode);
export const visibiliteDeCle = (c: string): VisibiliteQuete | null =>
  c === "public" ? { mode: "public" } : c === "membres:N2" ? { mode: "membres", niveau_minimum: "N2" }
    : c === "membres:N3" ? { mode: "membres", niveau_minimum: "N3" } : c === "equipe" ? { mode: "equipe" } : null;
export const visibilitesPermises = (max: VisibiliteQuete) =>
  Object.keys(OUVERTURE).filter((c) => OUVERTURE[c] <= OUVERTURE[cleVisibilite(max)]);

/** Crée la quête dans la guilde (ou renvoie celle déjà reliée au projet : jamais de doublon). */
export async function creerQueteActivation(jeton: string, projet: string, face: FaceActivation, visibilite: VisibiliteQuete,
  classe: string | null, fx: typeof fetch = fetch, referent = false, extras: { cadre?: CadreCtg | null; liens?: LiensCtg | null } = {},
): Promise<{ quete: string; creee: boolean; retour: RetourVersement }> {
  if (!activationOuverte()) throw new ErreurPublication(503, "La création de quêtes n'est pas encore ouverte sur ce site (clé du site absente).");
  // Une quête réservée (membres ou équipe) n'est créée que si la base de CTG la protège vraiment.
  if (visibilite.mode !== "public" && !(await protectionCtg(fx))) {
    throw new ErreurPublication(422, "ChangeTheGame ne protège pas encore les quêtes réservées : rien n'a été créé.", "visibility_not_enforced");
  }
  const liens = extras.liens && (extras.liens.territoires.length || extras.liens.entites.length) ? extras.liens : null;
  const r = await appeler({ action: "create", projet_id: projet,
    face: { ...face, audience: visibilite.mode === "public" ? "public" : "guilde",
      ...(liens ? { territoires: liens.territoires, entites: liens.entites } : {}) },
    visibilite, ...(classe ? { classe } : {}), ...(extras.cadre ? { cadre: extras.cadre } : {}),
    // Option B du 8/12 : le site atteste que la personne est référent·e du projet (vérifié par la base avant l'appel).
    ...(referent ? { referent: true } : {}) }, jeton, fx);
  return { quete: r.quest_id!, creee: r.created !== false, retour: retourVersement(r) };
}

/** Verse une fois les besoins choisis dans la quête (ensuite, ils vivent sur la quête). Renvoie les besoins créés. */
export async function verserBesoins(projet: string, quete: string,
  besoins: { id: string; titre: string; description: string | null; categorie: string }[], auteur: string, fx: typeof fetch = fetch) {
  if (!besoins.length) return [];
  const envoi = besoins.map((b) => ({ id: b.id, titre: b.titre, description: b.description, categorie: b.categorie, statut: "OPEN" }));
  const r = await appeler({ action: "needs_push", projet_id: projet, quest_id: quete, besoins: envoi, auteur }, undefined, fx);
  await noterBesoinsPousses(projet, envoi, r.besoins ?? []);
  return (r.besoins ?? []) as { id: string; need_id: string | null }[];
}

/** Inscrit les parties prenantes choisies sur la quête (CTG respecte les retraits et ignore qui n'est pas dans la guilde). */
export interface PersonneQuete { id: string; niveau: string; intention?: string | null; cadre_version?: number | null; accepte_le?: string | null }
export async function inscrirePersonnes(projet: string, quete: string, personnes: PersonneQuete[], fx: typeof fetch = fetch) {
  if (!personnes.length) return [];
  // Intention (tagline, 300 caractères) et version du cadre acceptée (changethegame#99) : CTG ne remplit qu'une intention
  // vide et ne fait que monter la version ; la personne règle ensuite les siennes sur ChangeTheGame.
  const r = await appeler({ action: "register_push", projet_id: projet, quest_id: quete,
    personnes: personnes.map((p) => ({ profil_id: p.id, niveau: p.niveau,
      ...(p.intention?.trim() ? { intention: p.intention.trim().slice(0, 300) } : {}),
      ...(p.cadre_version ? { cadre_version: p.cadre_version, ...(p.accepte_le ? { accepte_le: p.accepte_le } : {}) } : {}) })) }, undefined, fx);
  return ((r as { personnes?: unknown[] }).personnes ?? []) as { profil_id: string; etat: string }[];
}

/** Besoins de la quête, lus en direct (option C du 8/12 : après l'activation, ils vivent sur la quête). */
export interface BesoinQuete { need_id: string; titre: string; description: string | null; categorie: string; statut: string; propositions_en_attente: number }
export async function besoinsDeLaQuete(projet: string, quete: string, fx: typeof fetch = fetch): Promise<BesoinQuete[]> {
  if (!activationOuverte()) return [];
  const r = await appeler({ action: "needs", projet_id: projet, quest_id: quete }, undefined, fx);
  return ((r.besoins ?? []) as BesoinQuete[]).filter((b) => b.statut === "OPEN");
}

/*
 * Gestes vers la quête (8/12, suite de la file « À valider ») : seulement pour une quête activée depuis le site,
 * au nom de la personne qui valide (auteur), une fois chacun (identifiant du site, idempotent chez CTG).
 */
export async function posterNouvelle(projet: string, quete: string, nouvelle: { id: string; titre: string; texte: string },
  auteur: string, fx: typeof fetch = fetch): Promise<string | null> {
  if (!activationOuverte()) throw new ErreurPublication(503, "Les gestes vers la quête ne sont pas encore ouverts (clé du site absente).");
  const r = await appeler({ action: "news", projet_id: projet, quest_id: quete,
    nouvelle: { id: nouvelle.id, titre: nouvelle.titre.slice(0, 200), texte: nouvelle.texte.slice(0, 8000) }, auteur }, undefined, fx);
  return r.update_id ?? null;
}
/** Besoin posté directement sur la quête (il vit sur la quête : rien n'est gardé dans la base). */
export async function posterBesoin(projet: string, quete: string, besoin: { id: string; titre: string; description: string | null },
  auteur: string, fx: typeof fetch = fetch) {
  if (!activationOuverte()) throw new ErreurPublication(503, "Les gestes vers la quête ne sont pas encore ouverts (clé du site absente).");
  await appeler({ action: "needs_push", projet_id: projet, quest_id: quete, auteur,
    besoins: [{ id: besoin.id, titre: besoin.titre.slice(0, 200), description: besoin.description, categorie: "GENERAL", statut: "OPEN" }] }, undefined, fx);
}

/** Proposition validée → geste sur la quête. Renvoie null si tout est parti, sinon le message d'erreur (noté dans la base). */
export async function envoyerEvolution(d: DecisionEvolution, evolution: string, auteur: string, fx: typeof fetch = fetch): Promise<string | null> {
  if (!d.quete) return null;
  let erreur: string | null = null;
  try {
    if (d.type === "synthese") {
      await posterNouvelle(d.projet, d.quete, { id: `evolution-${evolution}`, titre: "Mise à jour du projet", texte: d.texte }, auteur, fx);
    } else if (d.type === "besoin" && d.besoin) {
      await verserBesoins(d.projet, d.quete, [{ id: d.besoin, titre: d.texte.slice(0, 200), description: null, categorie: "GENERAL" }], auteur, fx);
    } else if (d.type === "personne" && d.cible) {
      await inscrirePersonnes(d.projet, d.quete, [{ id: d.cible, niveau: "equipe" }], fx);
    } else return null;
  } catch (e) { erreur = e instanceof Error ? e.message : String(e); }
  await noterEvolutionCtg(evolution, erreur).catch((e) => console.error("Geste vers la quête (trace) :", e));
  return erreur;
}

/** Semaine ISO (« 2026-W50 ») : clé des rappels, une notification par personne et par semaine. */
export function semaineIso(d: Date): string {
  const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
  const jour = t.getUTCDay() || 7;
  t.setUTCDate(t.getUTCDate() + 4 - jour);
  const debut = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
  const n = Math.ceil(((t.getTime() - debut.getTime()) / 86400000 + 1) / 7);
  return `${t.getUTCFullYear()}-W${String(n).padStart(2, "0")}`;
}

/** Texte des rappels du lundi (3B) : court, sans contenu des propositions (seulement les titres des projets). */
export function notificationRappel(r: RappelAValider, site: string, semaine: string, coordination = r.coordination) {
  const total = r.projets.reduce((s, p) => s + p.n, 0);
  const lien = r.projets.length === 1 ? `${site}/membre/projets/${r.projets[0].projet}#a-valider`
    : coordination ? `${site}/membre/coordination/a-valider` : `${site}/membre`;
  const liste = r.projets.slice(0, 8).map((p) => `• ${p.titre} (${p.n})`).join("\n");
  return {
    profil_id: r.profil,
    titre: `${total} nouveauté${total > 1 ? "s" : ""} du Pilote à valider`.slice(0, 140),
    texte: `Le Pilote a repéré du neuf dans ${r.projets.length > 1 ? "vos projets" : "votre projet"} sur troistiers.space :\n${liste}${r.projets.length > 8 ? "\n…" : ""}`.slice(0, 1000),
    lien,
    cle: `a-valider:${semaine}:${r.profil}`,
  };
}

export async function envoyerRappels(maintenant = new Date(), fx: typeof fetch = fetch): Promise<{ envoyes: number; deja: number; hors: number }> {
  const bilan = { envoyes: 0, deja: 0, hors: 0 };
  const site = env("SITE_URL")?.replace(/\/+$/, "");
  if (!activationOuverte() || !site) return bilan;
  const rappels = await rappelsAValider();
  if (!rappels.length) return bilan;
  const semaine = semaineIso(maintenant);
  const notifications = rappels.map((r) => notificationRappel(r, site, semaine, r.coordination));
  for (let i = 0; i < notifications.length; i += 200) {
    const r = await appeler({ action: "notify", notifications: notifications.slice(i, i + 200) }, undefined, fx);
    for (const n of ((r as { notifications?: { etat: string }[] }).notifications ?? [])) {
      if (n.etat === "envoyee") bilan.envoyes++; else if (n.etat === "deja_envoyee") bilan.deja++; else bilan.hors++;
    }
  }
  return bilan;
}

/** Heure de Bruxelles : lundi, 9 h passées ? */
export function lundiMatinBruxelles(d: Date): boolean {
  const parts = new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Brussels", weekday: "short", hour: "2-digit", hourCycle: "h23" }).formatToParts(d);
  const jour = parts.find((p) => p.type === "weekday")?.value;
  const heure = Number(parts.find((p) => p.type === "hour")?.value);
  return jour === "Mon" && heure >= 9;
}

/** Vérifie toutes les heures ; le lundi après 9 h, envoie les rappels (CTG n'envoie qu'une fois par clé et par semaine). */
export function demarrerRappelsAValider() {
  const g = globalThis as { __rappelsAValider?: string };
  if (g.__rappelsAValider !== undefined || !activationOuverte() || !env("SITE_URL")) return;
  g.__rappelsAValider = "";
  const tour = async () => {
    const now = new Date();
    if (!lundiMatinBruxelles(now) || g.__rappelsAValider === semaineIso(now)) return;
    try {
      const b = await envoyerRappels(now);
      g.__rappelsAValider = semaineIso(now);
      if (b.envoyes || b.deja || b.hors) console.log(`Rappels « À valider » : ${b.envoyes} envoyé(s), ${b.deja} déjà envoyé(s), ${b.hors} hors guilde.`);
    } catch (e) { console.error("Rappels « À valider » :", e); }
  };
  setTimeout(tour, 60_000).unref?.();
  setInterval(tour, 60 * 60_000).unref?.();
}

/*
 * Veto de la coordination (option B du 8/12) : suspendre = la quête redevient un brouillon privé sur ChangeTheGame
 * (réversible) ; archiver = retirée pour de bon (même geste, sans reprise) ; reprendre = remise en ligne avec sa
 * face et sa visibilité (titre et résumé du projet réappliqués).
 */
export async function retirerQueteActivee(projet: string, quete: string, fx: typeof fetch = fetch) {
  if (!activationOuverte()) throw new ErreurPublication(503, "La clé du site n'est pas posée : rien n'a été changé sur ChangeTheGame.");
  await appeler({ action: "withdraw", projet_id: projet, quest_id: quete }, undefined, fx);
}
export async function reprendreQueteActivee(projet: string, quete: string, face: FaceActivation, visibilite: VisibiliteQuete, fx: typeof fetch = fetch) {
  if (!activationOuverte()) throw new ErreurPublication(503, "La clé du site n'est pas posée : rien n'a été changé sur ChangeTheGame.");
  if (visibilite.mode !== "public" && !(await protectionCtg(fx))) {
    throw new ErreurPublication(422, "ChangeTheGame ne protège pas encore les quêtes réservées : la quête reste suspendue.", "visibility_not_enforced");
  }
  await appeler({ action: "update", projet_id: projet, quest_id: quete, validee: true,
    face: { ...face, audience: visibilite.mode === "public" ? "public" : "guilde" }, visibilite }, undefined, fx);
}

/** Prévient la coordination qu'un·e référent·e a activé une quête (une notification par personne et par quête). */
export async function prevenirCoordination(coordination: string[], quete: string, titre: string, referent: string, lienFiche: string, fx: typeof fetch = fetch) {
  const dest = coordination.filter((c) => c !== referent);
  if (!dest.length || !activationOuverte()) return 0;
  const r = await appeler({ action: "notify", notifications: dest.slice(0, 200).map((c) => ({
    profil_id: c, titre: `Quête activée : ${titre}`.slice(0, 140),
    texte: "Le ou la référent·e a créé la quête de ce projet sur ChangeTheGame. Vous pouvez la suspendre ou l'archiver depuis l'écran d'activation du site.",
    lien: lienFiche, cle: `quete-activee:${quete}:${c}` })) }, undefined, fx);
  return ((r as { notifications?: { etat: string }[] }).notifications ?? []).filter((n) => n.etat === "envoyee").length;
}

/*
 * Activation complète (changethegame#99, 9/12) : cadre (versé une fois, contrat en brouillon chez CTG), territoires,
 * lieux et organisations (identifiants CTG seulement ; l'entité donne son accord sur CTG).
 */
export const RUBRIQUES_CTG = ["reunions", "reunions_note", "enveloppe", "attentes", "confidentialite_niveau", "confidentialite",
  "type_groupe", "qui_peut_entrer", "duree", "sortie"] as const;
export interface CadreCtg { version: number; intention: string; publie_le?: string; personnes_pressenties?: string[]; modalites: Record<string, string> }
export type RoleEntite = "lieu_concerne" | "partenaire" | "financeur" | "commanditaire";
export interface LiensCtg { territoires: string[]; entites: { type: "GUILD" | "COMPANY"; id: string; role: RoleEntite }[] }
export interface RetourVersement {
  cadre?: { etat: "verse" | "deja_verse"; version?: number; mode_entree?: string; contrat?: { etat: "brouillon" | "deja_un_contrat"; id?: string } } | null;
  entites?: { type: string; id: string; role: string; etat: "valide" | "en_attente" | "deja_lie" | "inconnu" }[];
  territoires?: { id: string; etat: "ajoute" | "deja_lie" | "inconnu" }[];
}
const retourVersement = (r: Record<string, unknown>): RetourVersement => ({
  cadre: (r.cadre as RetourVersement["cadre"]) ?? null,
  entites: Array.isArray(r.entites) ? (r.entites as RetourVersement["entites"]) : [],
  territoires: Array.isArray(r.territoires) ? (r.territoires as RetourVersement["territoires"]) : [],
});
const UUID_CTG = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Le cadre publié, au format de CTG : seules les rubriques connues, textes de 2000 caractères au plus. */
export function cadrePourCtg(c: { version: number; intention: string; modalites: Record<string, unknown>; publie_le?: string; pressenties?: unknown[] },
  modeEntree?: string | null): CadreCtg {
  const modalites: Record<string, string> = {};
  for (const k of RUBRIQUES_CTG) {
    const v = c.modalites?.[k];
    if (typeof v === "string" && v.trim()) modalites[k] = v.trim().slice(0, 2000);
  }
  const mode = modeEntree === "validation" ? "sous_validation" : modeEntree;
  if (mode === "ouvert" || mode === "sous_validation" || mode === "ferme") modalites.mode_entree = mode;
  const pressenties = (c.pressenties ?? []).filter((x): x is string => typeof x === "string" && x.trim() !== "").map((x) => x.trim().slice(0, 200)).slice(0, 100);
  return { version: c.version, intention: c.intention.slice(0, 300), ...(c.publie_le ? { publie_le: c.publie_le } : {}),
    ...(pressenties.length ? { personnes_pressenties: pressenties } : {}), modalites };
}

/**
 * Territoires et entités reliés au projet, en identifiants CTG : territoires de CTG ; lieux (fiche de guilde, ou fiche
 * Space2 dont on connaît la guilde : `guildeDuLieu`) comme lieu concerné ; organisations avec leur rôle. Sans fiche CTG : rien.
 */
export function liensPourCtg(
  reperes: { territoires: { id: string | null }[]; lieux: { cible: string | null; id: string | null }[] } | null,
  organisations: { cible: string | null; id: string | null; role: string | null }[],
  guildeDuLieu: (idSpace2: string) => string | null,
): LiensCtg {
  const territoires = [...new Set((reperes?.territoires ?? []).map((t) => t.id).filter((x): x is string => !!x && UUID_CTG.test(x)))];
  const entites = new Map<string, LiensCtg["entites"][number]>();
  const ajouter = (type: "GUILD" | "COMPANY", id: string | null, role: RoleEntite) => {
    if (id && UUID_CTG.test(id)) entites.set(`${type}:${id}:${role}`, { type, id, role });
  };
  for (const l of reperes?.lieux ?? []) {
    if (l.cible === "ctg_guild") ajouter("GUILD", l.id, "lieu_concerne");
    else if (l.cible === "space2_lieu" && l.id) ajouter("GUILD", guildeDuLieu(l.id), "lieu_concerne");
  }
  const ROLES: Record<string, RoleEntite> = { partenaire: "partenaire", financeur: "financeur", commanditaire: "commanditaire",
    lieu_concerne: "lieu_concerne", lieu_titre: "lieu_concerne" };
  for (const o of organisations) {
    const role = ROLES[o.role ?? ""] ?? "partenaire";
    if (o.cible === "ctg_guild") ajouter("GUILD", o.id, role);
    else if (o.cible === "ctg_company") ajouter("COMPANY", o.id, role);
  }
  return { territoires, entites: [...entites.values()] };
}

/** Pour une quête activée avant (une fois) : verser le cadre, puis les liens. */
export async function verserCadre(projet: string, quete: string, cadre: CadreCtg, fx: typeof fetch = fetch): Promise<RetourVersement> {
  if (!activationOuverte()) throw new ErreurPublication(503, "La clé du site n'est pas posée : rien n'a été versé.");
  return retourVersement(await appeler({ action: "cadre_push", projet_id: projet, quest_id: quete, cadre }, undefined, fx));
}
export async function verserLiens(projet: string, quete: string, liens: LiensCtg, fx: typeof fetch = fetch): Promise<RetourVersement> {
  if (!activationOuverte()) throw new ErreurPublication(503, "La clé du site n'est pas posée : rien n'a été versé.");
  return retourVersement(await appeler({ action: "liens_push", projet_id: projet, quest_id: quete, ...liens }, undefined, fx));
}

/** Bilan lisible d'un versement (pour l'écran d'activation). */
export function bilanVersement(r: RetourVersement): string[] {
  const b: string[] = [];
  if (r.cadre) {
    b.push(r.cadre.etat === "verse" ? `Cadre v${r.cadre.version ?? "?"} versé dans la quête.` : "La quête avait déjà un cadre : rien n'a changé.");
    if (r.cadre.contrat?.etat === "brouillon") b.push("Contrat de quête créé en brouillon (à relire puis envoyer à la signature sur ChangeTheGame).");
    else if (r.cadre.contrat?.etat === "deja_un_contrat") b.push("La quête avait déjà un contrat : pas de second brouillon.");
  }
  const n = (xs: { etat: string }[] | undefined, e: string) => (xs ?? []).filter((x) => x.etat === e).length;
  const t = r.territoires ?? [];
  if (t.length) b.push(`Territoires : ${n(t, "ajoute")} ajouté(s)${n(t, "deja_lie") ? `, ${n(t, "deja_lie")} déjà reliés` : ""}${n(t, "inconnu") ? `, ${n(t, "inconnu")} inconnu(s) sur ChangeTheGame` : ""}.`);
  const e = r.entites ?? [];
  if (e.length) b.push(`Lieux et organisations : ${n(e, "valide")} relié(s)${n(e, "en_attente") ? `, ${n(e, "en_attente")} en attente de leur accord (leurs responsables sont prévenus)` : ""}${n(e, "deja_lie") ? `, ${n(e, "deja_lie")} déjà reliés` : ""}${n(e, "inconnu") ? `, ${n(e, "inconnu")} inconnu(s) sur ChangeTheGame` : ""}.`);
  return b;
}
