import { beforeEach, describe, expect, it, vi } from "vitest";

const notes: unknown[][] = [];
let faces: unknown[] = [];
let aPublier: unknown[] = [];
const publiees: unknown[][] = [];
const fusions: unknown[][] = [];
const pousses: unknown[][] = [];
let aPousser: unknown[] = [];
const releves: unknown[][] = [];
let transparents: unknown[] = [];
const enregistres: unknown[][] = [];
const attentes: unknown[][] = [];
const decisions: unknown[][] = [];
let contenus: Record<string, unknown> = {};
const envois: unknown[][] = [];
let curseur: string | null = null;
const curseurs: unknown[][] = [];
const integres: unknown[][] = [];
let integrerEchoue = false;
const tracesEvolution: unknown[][] = [];
let rappels: unknown[] = [];
vi.mock("../src/lib/base", () => ({
  baseConfiguree: () => true,
  noterEvolutionCtg: async (...a: unknown[]) => { tracesEvolution.push(a); },
  rappelsAValider: async () => rappels,
  facesASynchroniser: async () => faces,
  noterSynchroCtg: async (...a: unknown[]) => { notes.push(a); },
  nouvellesAPublier: async () => aPublier,
  projetsBesoinsASynchroniser: async () => [{ projet: "p1", quete: "q1" }],
  fusionnerBesoinsCtg: async (...a: unknown[]) => { fusions.push(a); return aPousser; },
  noterBesoinsPousses: async (...a: unknown[]) => { pousses.push(a); },
  releverQuetesCtg: async (q: unknown[]) => { releves.push(q); return 1; },
  projetsACreerAuto: async () => transparents,
  enregistrerCreationAuto: async (...a: unknown[]) => { enregistres.push(a); },
  appliquerDecisionCtg: async (...a: unknown[]) => { decisions.push(a); return true; },
  noterAttentePublication: async (...a: unknown[]) => { attentes.push(a); },
  noterNouvellePubliee: async (...a: unknown[]) => { publiees.push(a); },
  projetsContenuCtg: async () => Object.keys(contenus),
  contenuCtg: async (p: string) => contenus[p] ?? null,
  noterContenuCtg: async (...a: unknown[]) => { envois.push(a); },
  curseurCtg: async () => curseur,
  noterCurseurCtg: async (...a: unknown[]) => { curseurs.push(a); },
  integrerRetoursCtg: async (...a: unknown[]) => {
    if (integrerEchoue) throw new Error("base lente");
    integres.push(a); return { taches: 1, nees_sur_ctg: 0, heures: 0, ignorees: 0, evenements: 0 };
  },
}));
vi.mock("../src/lib/ctg", () => ({ ctgConfiguree: () => true, urlFonctionsCtg: () => "https://ctg.test/functions/v1" }));

const m = await import("../src/lib/publication-ctg");
const { empreinte, faceEnvoyee, publiableAuto, publierSurCtg, synchroniserQuetes, oublierProtection, attendProtection } = m;

const PUBLIC = { mode: "public" };
const N2 = { mode: "membres", niveau_minimum: "N2" };
const N3 = { mode: "membres", niveau_minimum: "N3" };
const face = (o: Record<string, unknown> = {}) => ({
  publiable: true, raisons: [], audience: "public", titre: "Journée", resume: "Résumé", besoins: null, nature: "PROJECT",
  statut: "OPEN", etiquettes: ["famille:coordination"], territoires: [], territoire: "Chastre", territoire_non_relie: null,
  lien_retour: "https://troistiers.space/projets/p1", ctg_quete_id: "q1", publie_le: null, validee_le: "2026-11-26",
  proposition_en_attente: false, visibilite: PUBLIC, niveau_fiche: 0, ...o,
}) as any;

/** Faux guild-quest-sync : note chaque appel ; `protegee` = ce que la base de CTG garantit. */
function fauxCtg(protegee: boolean, reponse?: (corps: any) => { status: number; body: any }) {
  const appels: any[] = [];
  const fx = vi.fn(async (_u: string, init: any) => {
    const corps = JSON.parse(init.body);
    appels.push({ corps, jeton: init.headers.authorization, cle: init.headers["x-site-key"] });
    const r = reponse?.(corps) ?? { status: 200, body: corps.action === "status" ? { ok: true } : { quest_id: "q-ctg" } };
    return new Response(JSON.stringify({ ...r.body, visibilite_appliquee_par_la_base: protegee }), { status: r.status });
  });
  return { fx, appels };
}

describe("publication automatique des quêtes (visibilité)", () => {
  beforeEach(() => {
    notes.length = 0;
    oublierProtection();
    process.env.CTG_PUBLICATION_AUTO = "true";
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    delete process.env.BAC_A_SABLE;
  });

  it("n'envoie que les champs de présentation", () => {
    expect(Object.keys(faceEnvoyee(face({ budget: 5000 })))).toEqual(
      ["titre", "resume", "besoins", "nature", "statut", "etiquettes", "lien_retour", "audience"]);
  });

  it("publiable : publique toujours ; réservée seulement si CTG la protège ; jamais sans visibilité", () => {
    expect(publiableAuto(face())).toBe(true);
    expect(publiableAuto(face({ visibilite: N2, audience: "guilde" }))).toBe(false);
    expect(publiableAuto(face({ visibilite: N2, audience: "guilde" }), true)).toBe(true);
    expect(attendProtection(face({ visibilite: N3 }), false)).toBe(true);
    expect(publiableAuto(face({ visibilite: null }), true)).toBe(false);
  });

  it("l'empreinte change avec la visibilité ; « retrait » sans visibilité", () => {
    expect(empreinte(face())).not.toBe(empreinte(face({ visibilite: N2 })));
    expect(empreinte(face({ visibilite: N2 }))).not.toBe(empreinte(face({ visibilite: N3 })));
    expect(empreinte(face({ visibilite: null }))).toBe("retrait");
    expect(empreinte(face({ publiable: false }))).toBe("retrait");
  });

  it("création publique : la visibilité part avec la face, au nom de la personne", async () => {
    const { fx, appels } = fauxCtg(false);
    expect(await publierSurCtg("jeton", "p1", face(), fx as any)).toBe("q-ctg");
    expect(appels).toHaveLength(1);
    expect(appels[0].corps).toMatchObject({ action: "create", visibilite: PUBLIC });
    expect(appels[0].jeton).toBe("Bearer jeton");
  });

  it("création réservée (N2, N3) : status d'abord, puis envoi seulement si la base de CTG protège", async () => {
    for (const v of [N2, N3]) {
      oublierProtection();
      const { fx, appels } = fauxCtg(true);
      await publierSurCtg("jeton", "p1", face({ visibilite: v, audience: "guilde" }), fx as any);
      expect(appels.map((a) => a.corps.action)).toEqual(["status", "create"]);
      expect(appels[1].corps.visibilite).toEqual(v);
    }
  });

  it("création réservée refusée tant que la protection est fausse (rien n'est envoyé)", async () => {
    const { fx, appels } = fauxCtg(false);
    await expect(publierSurCtg("jeton", "p1", face({ visibilite: N2 }), fx as any)).rejects.toMatchObject({ code: "visibility_not_enforced" });
    expect(appels.map((a) => a.corps.action)).toEqual(["status"]);
  });

  it("422 visibility_not_enforced et 400 invalid_visibility de CTG sont signalés", async () => {
    let { fx } = fauxCtg(true, (c) => c.action === "status" ? { status: 200, body: { ok: true } } : { status: 422, body: { error: "visibility_not_enforced" } });
    await expect(publierSurCtg("j", "p1", face({ visibilite: N2 }), fx as any)).rejects.toMatchObject({ code: "visibility_not_enforced" });
    oublierProtection();
    ({ fx } = fauxCtg(true, () => ({ status: 400, body: { error: "invalid_visibility", detail: "mode" } })));
    await expect(publierSurCtg("j", "p1", face(), fx as any)).rejects.toMatchObject({ code: "invalid_visibility" });
  });

  it("jamais de quête pour un projet sans visibilité (sensible ou réservé à l'équipe)", async () => {
    const { fx, appels } = fauxCtg(true);
    await expect(publierSurCtg("j", "p1", face({ visibilite: null }), fx as any)).rejects.toThrow();
    expect(appels).toHaveLength(0);
  });

  it("synchro : publique et réservée mises à jour quand CTG protège ; retrait sans visibilité ; inchangé ignoré", async () => {
    faces = [
      { projet: "p0", quete: "q0", empreinte: empreinte(face()), face: face() },
      { projet: "p1", quete: "q1", empreinte: "ancienne", face: face({ titre: "Changé" }) },
      { projet: "p2", quete: "q2", empreinte: "ancienne", face: face({ visibilite: N3, audience: "guilde" }) },
      { projet: "p3", quete: "q3", empreinte: "ancienne", face: face({ visibilite: null, audience: null }) },
    ];
    const { fx, appels } = fauxCtg(true);
    expect(await synchroniserQuetes(fx as any)).toEqual({ envoyees: 3, inchangees: 1, erreurs: 0, en_attente: 0 });
    expect(appels.map((a) => a.corps.action)).toEqual(["status", "update", "update", "withdraw"]);
    expect(appels[2].corps.visibilite).toEqual(N3);
    expect(appels[3].corps.face).toBeUndefined();
    expect(appels.every((a) => a.jeton === undefined)).toBe(true);
  });

  it("synchro : une quête réservée attend tant que CTG ne protège pas (rien envoyé, signalé, empreinte gardée)", async () => {
    faces = [{ projet: "p2", quete: "q2", empreinte: "ancienne", face: face({ visibilite: N2 }) }];
    const { fx, appels } = fauxCtg(false);
    expect(await synchroniserQuetes(fx as any)).toEqual({ envoyees: 0, inchangees: 0, erreurs: 0, en_attente: 1 });
    expect(appels.map((a) => a.corps.action)).toEqual(["status"]);
    expect(notes[0]).toEqual(["p2", "ancienne", expect.stringContaining("en attente")]);
  });

  it("interrupteur fermé ou bac à sable : rien n'est envoyé", async () => {
    process.env.CTG_PUBLICATION_AUTO = "false";
    const { fx } = fauxCtg(true);
    expect((await synchroniserQuetes(fx as any)).envoyees).toBe(0);
    process.env.CTG_PUBLICATION_AUTO = "true";
    process.env.BAC_A_SABLE = "true";
    expect(m.publicationAutoActive()).toBe(false);
    expect(fx).not.toHaveBeenCalled();
  });

  it("nouvelles (B3) : seules les nouvelles validées partent, titre et texte seulement, auteur = qui a validé", async () => {
    publiees.length = 0;
    aPublier = [
      { id: "n1", projet: "p1", quete: "q1", titre: "Nouvelle étape : Fin de chantier", texte: "Terminé.", auteur: "u1" },
      { id: "n2", projet: "p2", quete: "q2", titre: "T", texte: "X", auteur: null },
    ];
    const { fx, appels } = fauxCtg(true, (c) => c.projet_id === "p2"
      ? { status: 404, body: { error: "quest_not_linked" } } : { status: 200, body: { quest_id: c.quest_id, update_id: "u-ctg" } });
    expect(await m.publierNouvelles(fx as any)).toEqual({ envoyees: 1, erreurs: 1 });
    expect(appels[0].corps).toEqual({ action: "news", projet_id: "p1", quest_id: "q1",
      nouvelle: { id: "n1", titre: "Nouvelle étape : Fin de chantier", texte: "Terminé." }, auteur: "u1" });
    expect(appels[1].corps.auteur).toBeUndefined();
    expect(appels.every((a) => a.jeton === undefined && a.cle.length >= 32)).toBe(true);
    expect(publiees).toEqual([["n1", "u-ctg", null], ["n2", null, "quest_not_linked"]]);
  });

  it("nouvelles : rien ne part interrupteur fermé", async () => {
    process.env.CTG_PUBLICATION_AUTO = "false";
    aPublier = [{ id: "n1", projet: "p1", quete: "q1", titre: "T", texte: "X", auteur: null }];
    const { fx } = fauxCtg(true);
    expect(await m.publierNouvelles(fx as any)).toEqual({ envoyees: 0, erreurs: 0 });
    expect(fx).not.toHaveBeenCalled();
  });

  it("besoins (B4) : lecture CTG → fusion par la base → envoi de ce qu'elle retient, noté ensuite", async () => {
    fusions.length = 0; pousses.length = 0;
    aPousser = [{ id: "b1", titre: "Bénévoles", categorie: "VOLUNTEER", statut: "OPEN" }];
    const ctg = { quest_id: "q1", besoins: [{ need_id: "n1", external_id: null, titre: "Salle" }], propositions_sans_besoin: 0 };
    const { fx, appels } = fauxCtg(true, (c) => ({ status: 200, body: c.action === "needs" ? ctg
      : { quest_id: "q1", besoins: [{ id: "b1", need_id: "n2", maj_le: "2026-11-28T10:00:00Z" }] } }));
    expect(await m.synchroniserBesoins(fx as any)).toEqual({ envoyes: 1, erreurs: 0 });
    expect(appels.map((a) => a.corps.action)).toEqual(["needs", "needs_push"]);
    expect((fusions[0][1] as any).besoins[0].need_id).toBe("n1");
    expect(appels[1].corps.besoins).toEqual(aPousser);
    expect(pousses[0]).toEqual(["p1", aPousser, [{ id: "b1", need_id: "n2", maj_le: "2026-11-28T10:00:00Z" }]]);
  });

  it("besoins : rien à envoyer → pas d'appel needs_push ; interrupteur fermé → aucun appel", async () => {
    aPousser = [];
    let { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { quest_id: "q1", besoins: [] } }));
    expect(await m.synchroniserBesoins(fx as any)).toEqual({ envoyes: 0, erreurs: 0 });
    expect(appels.map((a) => a.corps.action)).toEqual(["needs"]);
    process.env.CTG_PUBLICATION_AUTO = "false";
    ({ fx } = fauxCtg(true));
    await m.synchroniserBesoins(fx as any);
    expect(await m.propositionsAide("p1", "q1", fx as any)).toEqual([]);
    expect(fx).not.toHaveBeenCalled();
  });

  it("propositions : décision envoyée avec l'auteur, puis compteurs relus ; refus de CTG remonté", async () => {
    aPousser = [];
    const { fx, appels } = fauxCtg(true, (c) => c.action === "proposal_decide" && c.proposal_id === "x2"
      ? { status: 409, body: { error: "already_decided", detail: "proposition déjà traitée" } }
      : { status: 200, body: { quest_id: "q1", besoins: [], statut: "ACCEPTED" } });
    await m.deciderProposition("p1", "q1", "x1", "accept", "u1", fx as any);
    expect(appels[0].corps).toEqual({ action: "proposal_decide", projet_id: "p1", quest_id: "q1", proposal_id: "x1", decision: "accept", auteur: "u1" });
    expect(appels[1].corps.action).toBe("needs");
    await expect(m.deciderProposition("p1", "q1", "x2", "accept", "u1", fx as any)).rejects.toMatchObject({ code: "already_decided" });
  });

  it("quêtes à classer (B5) : relevé des quêtes de la guilde par la clé du site, rangé par la base", async () => {
    releves.length = 0;
    const quetes = [{ id: "q1", title: "Née sur CTG", projet_id: null }, { id: "q2", title: "Reliée", projet_id: "p2" }];
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { guild_id: "g", quests: quetes } }));
    expect(await m.releverQuetesAClasser(fx as any)).toBe(1);
    expect(appels[0].corps).toEqual({ action: "guild_quests" });
    expect(appels[0].jeton).toBeUndefined();
    expect(releves[0]).toEqual(quetes);
    const mauvais = fauxCtg(true, () => ({ status: 200, body: { guild_id: "g" } }));
    await expect(m.releverQuetesAClasser(mauvais.fx as any)).rejects.toThrow();
    process.env.CTG_PUBLICATION_AUTO = "false";
    const ferme = fauxCtg(true);
    expect(await m.releverQuetesAClasser(ferme.fx as any)).toBe(0);
    expect(ferme.fx).not.toHaveBeenCalled();
  });

  it("création automatique abandonnée (8/12) : create_auto n'est jamais appelée, même interrupteur ouvert", async () => {
    enregistres.length = 0; attentes.length = 0;
    transparents = [{ projet: "p1", titre: "Atelier compost à Ciney", territoire: "Ciney", face: face({ titre: "Atelier compost à Ciney" }), attente: null, en_attente: false }];
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { quests: [] } }));
    expect(await m.publierAutomatiques(fx as any)).toEqual({ publiees: 0, en_attente: 0, erreurs: 0 });
    await expect(m.publierAuto(transparents[0] as any, fx as any)).rejects.toMatchObject({ statut: 410 });
    expect(appels.some((a) => a.corps.action === "create_auto")).toBe(false);
    expect(enregistres).toEqual([]);
  });

  it("salle d'attente : non validée → retrait « privé » ; validée → mise à jour « validée » ; décisions CTG reprises au relevé", async () => {
    faces = [
      { projet: "p1", quete: "q1", empreinte: "ancienne", face: face({ visibilite: N2, validee_le: null }) },
      { projet: "p2", quete: "q2", empreinte: "retrait", face: face({ visibilite: N2 }) },
    ];
    let { fx, appels } = fauxCtg(true);
    await synchroniserQuetes(fx as any);
    const parProjet = Object.fromEntries(appels.filter((a) => a.corps.projet_id).map((a) => [a.corps.projet_id, a.corps]));
    expect(parProjet.p1).toMatchObject({ action: "withdraw", prive: true });
    expect(parProjet.p2).toMatchObject({ action: "update", validee: true });
    expect(empreinte(face({ validee_le: null }))).toBe("retrait");
    decisions.length = 0;
    ({ fx } = fauxCtg(true, () => ({ status: 200, body: { quests: [
      { id: "qa", projet_id: "pa", decision: "validated" }, { id: "qb", projet_id: "pb", decision: "private" },
      { id: "qc", projet_id: "pc", decision: null }, { id: "qd", projet_id: null, decision: "validated" }] } })));
    await m.releverQuetesAClasser(fx as any);
    expect(decisions).toEqual([["qa", "validated"], ["qb", "private"]]);
  });
});

describe("perméabilité, étape 2 : classe, tâches et registre", () => {
  const contenu = (o: Record<string, unknown> = {}) => ({
    projet: "p1", quete: "q1", classe: "missions", empreinte: null,
    taches: [{ id: "t1", titre: "Atelier", visibilite: "ouverte", statut: "TODO", echeance: null, ordre: 1, assignes: [] }],
    taches_retirees: ["t0"], registre: [{ profil_id: "u1", niveau: "lead", fin: null }], retires: ["u2"], ...o,
  });
  beforeEach(() => {
    process.env.CTG_PUBLICATION_AUTO = "true";
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    envois.length = 0;
    contenus = { p1: contenu() };
  });

  it("envoie les tâches puis le registre avec la classe, et note ce qui est parti", async () => {
    const { fx, appels } = fauxCtg(true);
    expect(await m.envoyerContenus(fx as any)).toEqual({ envoyes: 1, inchanges: 0, erreurs: 0 });
    expect(appels.map((a) => a.corps.action)).toEqual(["tasks_push", "register_push"]);
    expect(appels[0].corps).toMatchObject({ projet_id: "p1", quest_id: "q1",
      taches: [{ id: "t1", visibilite: "ouverte", statut: "TODO" }, { id: "t0", supprime: true }] });
    expect(appels[1].corps).toMatchObject({ classe: "missions",
      personnes: [{ profil_id: "u1", niveau: "lead" }, { profil_id: "u2", niveau: null }] });
    expect(appels.every((a) => a.cle === "k".repeat(40) && !a.jeton)).toBe(true);
    expect(envois[0]).toEqual(["p1", m.empreinteContenu(contenus.p1 as any), ["u1"], ["t1"]]);
  });

  it("n'envoie rien si rien n'a changé, ni interrupteur fermé", async () => {
    contenus = { p1: contenu({ empreinte: m.empreinteContenu(contenu() as any) }) };
    const { fx, appels } = fauxCtg(true);
    expect((await m.envoyerContenus(fx as any)).inchanges).toBe(1);
    process.env.CTG_PUBLICATION_AUTO = "false";
    contenus = { p1: contenu() };
    await m.envoyerContenus(fx as any);
    expect(appels).toEqual([]);
  });

  it("une erreur de ChangeTheGame est notée, le registre et les tâches envoyés restent ceux d'avant", async () => {
    const { fx } = fauxCtg(true, (c) => c.action === "register_push" ? { status: 422, body: { error: "unknown_class", detail: "classe inconnue : missions" } } : { status: 200, body: { quest_id: "q1" } });
    expect((await m.envoyerContenus(fx as any)).erreurs).toBe(1);
    expect(envois[0][2]).toBeNull();
    expect(envois[0][3]).toBeNull();
    expect(envois[0][4]).toContain("classe inconnue");
  });
});

describe("perméabilité, étape 3 : retours depuis ChangeTheGame", () => {
  const changes = { depuis: "2026-12-04T09:00:00Z", quetes: [
    { quest_id: "q1", projet_id: "p1", taches: [{ id: "t1", statut: "DONE" }] },
    { quest_id: "q9", projet_id: null, taches: [] }] };
  beforeEach(() => {
    process.env.CTG_PUBLICATION_AUTO = "true";
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    curseur = "2026-12-04T09:00:00Z"; curseurs.length = 0; integres.length = 0; integrerEchoue = false;
  });

  it("lit depuis le curseur, passe chaque quête reliée à la base, puis avance le curseur", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: changes }));
    expect(await m.releverRetours(fx as any)).toEqual({ quetes: 1, erreurs: 0 });
    expect(appels[0].corps).toEqual({ action: "changes", depuis: "2026-12-04T09:00:00.000Z" });
    expect(integres[0].slice(0, 2)).toEqual(["p1", "q1"]);
    expect(curseurs.length).toBe(1);
    expect(Date.parse(curseurs[0][1] as string)).toBeGreaterThan(Date.parse("2026-12-04T09:00:00Z"));
  });

  it("première lecture : 7 jours en arrière ; jamais plus de 91 jours", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { quetes: [] } }));
    curseur = null;
    await m.releverRetours(fx as any);
    expect(Math.round((Date.now() - Date.parse(appels[0].corps.depuis)) / 86400_000)).toBe(7);
    curseur = "2020-01-01T00:00:00Z";
    await m.releverRetours(fx as any);
    expect(Math.round((Date.now() - Date.parse(appels[1].corps.depuis)) / 86400_000)).toBe(91);
  });

  it("une erreur : le curseur n'avance pas (relu au tour suivant)", async () => {
    integrerEchoue = true;
    const { fx } = fauxCtg(true, () => ({ status: 200, body: changes }));
    expect((await m.releverRetours(fx as any)).erreurs).toBe(1);
    expect(curseurs).toEqual([]);
  });

  it("interrupteur fermé : rien n'est lu", async () => {
    process.env.CTG_PUBLICATION_AUTO = "false";
    const { fx, appels } = fauxCtg(true);
    await m.releverRetours(fx as any);
    expect(appels).toEqual([]);
  });
});

describe("activation d'une quête par la coordination (8/12)", () => {
  const faceA = { titre: "SDC", resume: "Aider les communes.", nature: "PROJECT", statut: "OPEN", etiquettes: [], lien_retour: "https://troistiers.space/projets/p1" } as any;
  beforeEach(() => {
    oublierProtection();
    delete process.env.CTG_PUBLICATION_AUTO;   // l'interrupteur de la synchro reste fermé : l'activation n'en dépend pas
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    delete process.env.BAC_A_SABLE;
  });

  it("ouverte avec la seule clé du site, jamais sans", () => {
    expect(m.publicationAutoActive()).toBe(false);
    expect(m.activationOuverte()).toBe(true);
    delete process.env.CTG_SITE_SYNC_KEY;
    expect(m.activationOuverte()).toBe(false);
  });

  it("visibilité : jamais plus ouverte que le projet", () => {
    expect(m.visibilitesPermises({ mode: "membres", niveau_minimum: "N2" })).toEqual(["membres:N2", "membres:N3", "equipe"]);
    expect(m.visibilitesPermises({ mode: "equipe" })).toEqual(["equipe"]);
    expect(m.visibilitesPermises({ mode: "public" })).toHaveLength(4);
  });

  it("crée au nom de la personne, avec la classe ; réservée seulement si CTG la protège", async () => {
    const { fx, appels } = fauxCtg(true);
    const r = await m.creerQueteActivation("jeton", "p1", faceA, { mode: "equipe" }, "groupe_de_travail", fx as never);
    expect(r.quete).toBe("q-ctg");
    const create = appels.find((x) => x.corps.action === "create");
    expect(create.jeton).toBe("Bearer jeton");
    expect(create.corps).toMatchObject({ projet_id: "p1", classe: "groupe_de_travail", visibilite: { mode: "equipe" }, face: { audience: "guilde" } });
    oublierProtection();
    const non = fauxCtg(false);
    await expect(m.creerQueteActivation("jeton", "p1", faceA, { mode: "equipe" }, null, non.fx as never)).rejects.toThrow(/protège/);
    expect(non.appels.some((x) => x.corps.action === "create")).toBe(false);
  });

  it("verse les besoins une fois et inscrit les personnes", async () => {
    const { fx, appels } = fauxCtg(true, (c) => ({ status: 200, body: c.action === "needs_push"
      ? { quest_id: "q1", besoins: [{ id: "b1", need_id: "n1" }] } : { quest_id: "q1", personnes: [{ profil_id: "u1", etat: "inscrit" }] } }));
    expect(await m.verserBesoins("p1", "q1", [{ id: "b1", titre: "Urbanistes", description: null, categorie: "SKILLS" }], "u0", fx as never))
      .toEqual([{ id: "b1", need_id: "n1" }]);
    expect(await m.inscrirePersonnes("p1", "q1", [{ id: "u1", niveau: "lead" }], fx as never)).toEqual([{ profil_id: "u1", etat: "inscrit" }]);
    expect(appels.map((x) => x.corps.action)).toEqual(["needs_push", "register_push"]);
    expect(appels[1].corps.personnes).toEqual([{ profil_id: "u1", niveau: "lead" }]);
  });
});

describe("gestes vers la quête et rappels du lundi (8/12)", () => {
  beforeEach(() => {
    tracesEvolution.length = 0;
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    process.env.SITE_URL = "https://troistiers.space/";
    delete process.env.BAC_A_SABLE;
  });
  const decision = (o: Record<string, unknown>) => ({ type: "synthese", projet: "p1", texte: "Nouveau contexte", besoin: null, cible: null, quete: "q1", ...o }) as any;

  it("synthèse validée → mise à jour de la quête au nom de la personne, une seule fois (identifiant stable)", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { update_id: "u9" } }));
    expect(await m.envoyerEvolution(decision({}), "e1", "u0", fx as never)).toBeNull();
    expect(appels[0].corps).toMatchObject({ action: "news", quest_id: "q1", auteur: "u0",
      nouvelle: { id: "evolution-e1", titre: "Mise à jour du projet", texte: "Nouveau contexte" } });
    expect(tracesEvolution).toEqual([["e1", null]]);
  });

  it("besoin → versé dans la quête ; personne → inscrite comme équipe ; erreur notée", async () => {
    const { fx, appels } = fauxCtg(true, (c) => c.action === "register_push"
      ? { status: 500, body: { error: "boom" } } : { status: 200, body: { quest_id: "q1", besoins: [] } });
    expect(await m.envoyerEvolution(decision({ type: "besoin", besoin: "b1", texte: "Un juriste" }), "e2", "u0", fx as never)).toBeNull();
    expect(appels[0].corps).toMatchObject({ action: "needs_push", besoins: [{ id: "b1", titre: "Un juriste", statut: "OPEN" }] });
    expect(await m.envoyerEvolution(decision({ type: "personne", cible: "u7" }), "e3", "u0", fx as never)).toBe("boom");
    expect(appels[1].corps.personnes).toEqual([{ profil_id: "u7", niveau: "equipe" }]);
    expect(tracesEvolution).toEqual([["e2", null], ["e3", "boom"]]);
  });

  it("rien sans quête activée, rien pour un lieu ou une tâche", async () => {
    const { fx, appels } = fauxCtg(true);
    expect(await m.envoyerEvolution(decision({ quete: null }), "e4", "u0", fx as never)).toBeNull();
    expect(await m.envoyerEvolution(decision({ type: "entite" }), "e5", "u0", fx as never)).toBeNull();
    expect(appels).toEqual([]);
    expect(tracesEvolution).toEqual([]);
  });

  it("semaine ISO et lundi matin à Bruxelles", () => {
    expect(m.semaineIso(new Date("2026-12-07T10:00:00Z"))).toBe("2026-W50");
    expect(m.semaineIso(new Date("2027-01-01T10:00:00Z"))).toBe("2026-W53");
    expect(m.lundiMatinBruxelles(new Date("2026-12-07T08:30:00Z"))).toBe(true);   // 9 h 30 à Bruxelles
    expect(m.lundiMatinBruxelles(new Date("2026-12-07T07:30:00Z"))).toBe(false);  // 8 h 30
    expect(m.lundiMatinBruxelles(new Date("2026-12-08T08:30:00Z"))).toBe(false);  // mardi
  });

  it("rappels : une notification par personne et par semaine, lien vers le projet ou la page de la coordination", async () => {
    rappels = [
      { profil: "r1", coordination: false, projets: [{ projet: "p1", titre: "SDC", n: 3, types: {} }] },
      { profil: "c1", coordination: true, projets: [{ projet: "p1", titre: "SDC", n: 3, types: {} }, { projet: "p2", titre: "Louvière", n: 1, types: {} }] },
    ];
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { notifications: [{ etat: "envoyee" }, { etat: "deja_envoyee" }] } }));
    expect(await m.envoyerRappels(new Date("2026-12-07T09:00:00Z"), fx as never)).toEqual({ envoyes: 1, deja: 1, hors: 0 });
    const n = appels[0].corps.notifications;
    expect(appels[0].corps.action).toBe("notify");
    expect(n[0]).toMatchObject({ profil_id: "r1", titre: "3 nouveautés du Pilote à valider", lien: "https://troistiers.space/membre/projets/p1#a-valider", cle: "a-valider:2026-W50:r1" });
    expect(n[1]).toMatchObject({ profil_id: "c1", titre: "4 nouveautés du Pilote à valider", lien: "https://troistiers.space/membre/coordination/a-valider" });
    expect(n[1].texte).toContain("• Louvière (1)");
  });

  it("rappels coupés sans SITE_URL ou sans clé du site", async () => {
    rappels = [{ profil: "r1", coordination: false, projets: [{ projet: "p1", titre: "SDC", n: 1, types: {} }] }];
    const { fx, appels } = fauxCtg(true);
    delete process.env.SITE_URL;
    expect(await m.envoyerRappels(new Date(), fx as never)).toEqual({ envoyes: 0, deja: 0, hors: 0 });
    process.env.SITE_URL = "https://troistiers.space";
    delete process.env.CTG_SITE_SYNC_KEY;
    expect(await m.envoyerRappels(new Date(), fx as never)).toEqual({ envoyes: 0, deja: 0, hors: 0 });
    expect(appels).toEqual([]);
  });
});

describe("activation par le référent et veto de la coordination (option B du 8/12)", () => {
  const faceA = { titre: "SDC", resume: "Aider les communes.", nature: "PROJECT", statut: "OPEN", etiquettes: [], lien_retour: "https://troistiers.space/projets/p1" } as any;
  beforeEach(() => { oublierProtection(); process.env.CTG_SITE_SYNC_KEY = "k".repeat(40); delete process.env.BAC_A_SABLE; });

  it("le site atteste le référent seulement quand c'est le cas", async () => {
    const { fx, appels } = fauxCtg(true);
    await m.creerQueteActivation("jeton", "p1", faceA, { mode: "public" }, null, fx as never, true);
    await m.creerQueteActivation("jeton", "p1", faceA, { mode: "public" }, null, fx as never);
    expect(appels.filter((x) => x.corps.action === "create").map((x) => x.corps.referent)).toEqual([true, undefined]);
  });

  it("suspendre = withdraw ; reprendre = update validée avec la face ; refusé si la réservée n'est pas protégée", async () => {
    const { fx, appels } = fauxCtg(true);
    await m.retirerQueteActivee("p1", "q1", fx as never);
    await m.reprendreQueteActivee("p1", "q1", faceA, { mode: "membres", niveau_minimum: "N2" }, fx as never);
    const actions = appels.map((x) => x.corps.action).filter((a) => a !== "status");
    expect(actions).toEqual(["withdraw", "update"]);
    expect(appels.find((x) => x.corps.action === "update").corps).toMatchObject({ quest_id: "q1", validee: true, face: { audience: "guilde" } });
    oublierProtection();
    const non = fauxCtg(false);
    await expect(m.reprendreQueteActivee("p1", "q1", faceA, { mode: "equipe" }, non.fx as never)).rejects.toThrow(/suspendue/);
    expect(non.appels.some((x) => x.corps.action === "update")).toBe(false);
  });

  it("prévient la coordination, sans le ou la référent·e, une fois par quête", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { notifications: [{ etat: "envoyee" }] } }));
    expect(await m.prevenirCoordination(["c1", "r1"], "q1", "SDC", "r1", "https://troistiers.space/membre/projets/p1/activer", fx as never)).toBe(1);
    expect(appels[0].corps.notifications).toEqual([expect.objectContaining({ profil_id: "c1", titre: "Quête activée : SDC", cle: "quete-activee:q1:c1" })]);
    expect(await m.prevenirCoordination(["r1"], "q1", "SDC", "r1", "https://x", fx as never)).toBe(0);
    expect(appels).toHaveLength(1);
  });
});

describe("activation complète : cadre, intentions, territoires et entités (changethegame#99)", () => {
  const faceA = { titre: "SDC", resume: "Aider les communes.", nature: "PROJECT", statut: "OPEN", etiquettes: [], lien_retour: "https://troistiers.space/projets/p1" } as any;
  const T = "11111111-1111-4111-8111-111111111111", G = "22222222-2222-4222-8222-222222222222", C = "33333333-3333-4333-8333-333333333333", L = "44444444-4444-4444-8444-444444444444";
  beforeEach(() => { oublierProtection(); process.env.CTG_SITE_SYNC_KEY = "k".repeat(40); delete process.env.BAC_A_SABLE; });

  it("cadre : seules les rubriques connues, mode d'entrée, pressenties", () => {
    const c = m.cadrePourCtg({ version: 2, intention: "x".repeat(400), publie_le: "2026-12-08T18:00:00Z", pressenties: ["Anne", " ", "Bruno"],
      modalites: { reunions: "regulieres", attentes: " Du temps ", inconnue: "non", type_groupe: "ferme", duree: "" } }, "validation");
    expect(c).toEqual({ version: 2, intention: "x".repeat(300), publie_le: "2026-12-08T18:00:00Z", personnes_pressenties: ["Anne", "Bruno"],
      modalites: { reunions: "regulieres", attentes: "Du temps", type_groupe: "ferme", mode_entree: "sous_validation" } });
  });

  it("liens : identifiants CTG seulement, lieu Space2 par sa guilde, rôles, sans doublon", () => {
    const l = m.liensPourCtg(
      { territoires: [{ id: T }, { id: null }, { id: T }], lieux: [{ cible: "space2_lieu", id: "briktrie" }, { cible: "space2_lieu", id: "sans" }, { cible: "ctg_guild", id: G }] },
      [{ cible: "ctg_company", id: C, role: "financeur" }, { cible: null, id: null, role: "partenaire" }, { cible: "ctg_guild", id: G, role: "lieu_titre" }],
      (x) => (x === "briktrie" ? L : null));
    expect(l.territoires).toEqual([T]);
    expect(l.entites).toEqual([{ type: "GUILD", id: L, role: "lieu_concerne" }, { type: "GUILD", id: G, role: "lieu_concerne" }, { type: "COMPANY", id: C, role: "financeur" }]);
  });

  it("create envoie cadre, territoires et entités ; le bilan se lit", async () => {
    const { fx, appels } = fauxCtg(true, (c) => ({ status: 200, body: c.action === "status" ? {} : { quest_id: "q1", created: true,
      cadre: { etat: "verse", version: 1, contrat: { etat: "brouillon", id: "k1" } }, territoires: [{ id: T, etat: "ajoute" }],
      entites: [{ type: "GUILD", id: G, role: "lieu_concerne", etat: "en_attente" }] } }));
    const cadre = m.cadrePourCtg({ version: 1, intention: "Aider", modalites: {} }, "ouvert");
    const r = await m.creerQueteActivation("j", "p1", faceA, { mode: "public" }, null, fx as never, false,
      { cadre, liens: { territoires: [T], entites: [{ type: "GUILD", id: G, role: "lieu_concerne" }] } });
    const create = appels.find((x) => x.corps.action === "create").corps;
    expect(create.cadre).toEqual({ version: 1, intention: "Aider", modalites: { mode_entree: "ouvert" } });
    expect(create.face).toMatchObject({ territoires: [T], entites: [{ type: "GUILD", id: G, role: "lieu_concerne" }] });
    const b = m.bilanVersement(r.retour);
    expect(b[0]).toMatch(/Cadre v1 versé/);
    expect(b.join(" ")).toMatch(/brouillon/);
    expect(b.join(" ")).toMatch(/1 en attente de leur accord/);
  });

  it("sans liens : la face n'en porte pas ; register_push porte intention et version", async () => {
    const { fx, appels } = fauxCtg(true, (c) => ({ status: 200, body: { quest_id: "q1", personnes: [] } }));
    await m.creerQueteActivation("j", "p1", faceA, { mode: "public" }, null, fx as never, false, { cadre: null, liens: { territoires: [], entites: [] } });
    expect(appels[0].corps.face.territoires).toBeUndefined();
    expect(appels[0].corps.cadre).toBeUndefined();
    await m.inscrirePersonnes("p1", "q1", [{ id: "u1", niveau: "equipe", intention: " Je viens aider ", cadre_version: 2, accepte_le: "2026-12-08" },
      { id: "u2", niveau: "suivi", intention: null, cadre_version: null }], fx as never);
    expect(appels[1].corps.personnes).toEqual([{ profil_id: "u1", niveau: "equipe", intention: "Je viens aider", cadre_version: 2, accepte_le: "2026-12-08" },
      { profil_id: "u2", niveau: "suivi" }]);
  });

  it("quête activée avant : cadre_push puis liens_push", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { cadre: { etat: "deja_verse" } } }));
    const r = await m.verserCadre("p1", "q1", { version: 1, intention: "x", modalites: {} }, fx as never);
    await m.verserLiens("p1", "q1", { territoires: [T], entites: [] }, fx as never);
    expect(appels.map((x) => x.corps.action)).toEqual(["cadre_push", "liens_push"]);
    expect(appels[1].corps).toMatchObject({ quest_id: "q1", territoires: [T], entites: [] });
    expect(m.bilanVersement(r)[0]).toMatch(/déjà un cadre/);
  });
});
