/**
 * Écriture vers ChangeTheGame depuis le site : activation d'une quête (référent·e ou coordination), gestes vers une quête
 * activée, versement du cadre et des liens, rappels du lundi. Tout passe par la fonction CTG guild-quest-sync, avec la
 * clé du site (CTG_SITE_SYNC_KEY, la même que SITE_SYNC_KEY côté CTG) et, pour ce qui se fait au nom d'une personne,
 * son jeton CTG.
 *
 * L'ancienne publication automatique (palier 2 : faces relues toutes les 15 minutes, tâches et registre envoyés,
 * retours relevés, interrupteur CTG_PUBLICATION_AUTO) a été abandonnée le 8/12 (process des chantiers) et retirée le
 * 10/12 (option 5A de l'audit de l'espace membres) : plus rien ne part vers CTG sans un clic d'une personne.
 */
import { ctgConfiguree, urlFonctionsCtg } from "./ctg";
import { baseConfiguree, noterBesoinsPousses, noterEvolutionCtg, rappelsAValider, type DecisionEvolution, type RappelAValider } from "./base";
import { estBacASable } from "./bac-a-sable";

const env = (k: string) => { const v = import.meta.env?.[k] ?? process.env[k]; return v === undefined || v === "" ? undefined : String(v); };

export class ErreurPublication extends Error {
  constructor(public statut: number, message: string, public code?: string) { super(message); }
}

/** Dernière valeur lue de « visibilite_appliquee_par_la_base » (relue dans chaque réponse de guild-quest-sync). */
let protection: { valeur: boolean; le: number } | null = null;
export const derniereProtection = () => protection?.valeur ?? null;
/** Pour les tests : oublier la dernière protection lue. */
export const oublierProtection = () => { protection = null; };

type Reponse = { quest_id?: string; update_id?: string; besoins?: unknown[]; [k: string]: unknown };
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

/*
 * Activation d'une quête par la coordination (décision de PA du 8/12, soir : création réelle réservée à la coordination).
 * Rien d'automatique : une création à la fois, relue sur l'écran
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

/**
 * Réunions et décisions (point 3, changethegame#100) : écrites sur la quête avec le jeton CTG de la personne, la base de
 * CTG vérifie qu'elle en est responsable (référent·e, lead) ou de sa coordination. `ref` vient du formulaire : renvoyer
 * deux fois le même formulaire ne crée rien de plus (« deja_creee »).
 */
export interface Reunion { titre: string; description?: string | null; debut: string; duree_minutes?: number; lien_visio?: string | null }
export interface DecisionQuete { titre: string; description?: string | null; options?: string[] | null; echeance?: string | null; choix_multiple?: boolean }
export const REF_GESTE = /^[0-9A-Za-z_.:-]{1,120}$/;
export type EtatGeste = "creee" | "deja_creee";

async function gesteAuNom(action: "meeting" | "decision", projet: string, quete: string, jeton: string | null, ref: string,
  contenu: Record<string, unknown>, fx: typeof fetch): Promise<EtatGeste> {
  if (!activationOuverte()) throw new ErreurPublication(503, "Les gestes vers la quête ne sont pas encore ouverts (clé du site absente).");
  if (!jeton) throw new ErreurPublication(401, "Reconnectez-vous avec ChangeTheGame pour agir sur la quête.");
  if (!REF_GESTE.test(ref)) throw new ErreurPublication(422, "Formulaire périmé : rechargez la page.");
  const r = await appeler({ action, projet_id: projet, quest_id: quete, ref, [action === "meeting" ? "reunion" : "decision"]: contenu }, jeton, fx);
  return r.etat === "deja_creee" ? "deja_creee" : "creee";
}
export const planifierReunion = (projet: string, quete: string, jeton: string | null, ref: string, reunion: Reunion, fx: typeof fetch = fetch) =>
  gesteAuNom("meeting", projet, quete, jeton, ref, { ...reunion }, fx);
export const lancerDecision = (projet: string, quete: string, jeton: string | null, ref: string, decision: DecisionQuete, fx: typeof fetch = fetch) =>
  gesteAuNom("decision", projet, quete, jeton, ref, { ...decision }, fx);

/** Refus de ChangeTheGame dits en clair. */
export function messageGesteQuete(e: unknown): string {
  if (!(e instanceof ErreurPublication)) return "ChangeTheGame n'a pas répondu. Réessayez dans un instant.";
  if (e.statut === 401) return "ChangeTheGame ne vous reconnaît plus : reconnectez-vous, puis réessayez.";
  if (e.statut === 403) return "ChangeTheGame refuse : seul·e le ou la référent·e de la quête ou la coordination peut le faire (ou la quête est en lecture seule).";
  if (e.statut === 410) return "La quête a été supprimée sur ChangeTheGame.";
  if (e.statut === 409) return "Ce projet n'est plus relié à cette quête.";
  if (e.statut === 422) return `ChangeTheGame refuse ce contenu : ${e.message}`;
  if (e.statut === 503) return e.message;
  return `ChangeTheGame : ${e.message}`;
}

/** « 2026-12-15T14:00 » saisi à Bruxelles → ISO (UTC), heure d'été comprise. null si la saisie est vide ou invalide. */
export function heureBruxelles(local: string): string | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(local.trim());
  if (!m) return null;
  const [an, mois, jour, h, min] = m.slice(1).map(Number);
  const brut = Date.UTC(an, mois - 1, jour, h, min);
  if (new Date(brut).getUTCDate() !== jour) return null;
  // Décalage de Bruxelles à cet instant (deux passes pour les jours de changement d'heure).
  const decalage = (t: number) => {
    const p = Object.fromEntries(new Intl.DateTimeFormat("en-GB", { timeZone: "Europe/Brussels", hourCycle: "h23",
      year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }).formatToParts(new Date(t)).map((x) => [x.type, x.value]));
    return Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute) - t;
  };
  let t = brut - decalage(brut);
  t = brut - decalage(t);
  return new Date(t).toISOString();
}

/** Options d'une décision, une par ligne ; vide = Pour / Contre / Abstention (choisi par CTG). */
export const optionsDecision = (texte: string) => texte.split(/\r?\n/).map((o) => o.trim()).filter(Boolean);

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
