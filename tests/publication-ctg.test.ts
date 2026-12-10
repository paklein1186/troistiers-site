import { beforeEach, describe, expect, it, vi } from "vitest";

const tracesEvolution: unknown[][] = [];
let rappels: unknown[] = [];
vi.mock("../src/lib/base", () => ({
  baseConfiguree: () => true,
  noterEvolutionCtg: async (...a: unknown[]) => { tracesEvolution.push(a); },
  rappelsAValider: async () => rappels,
  noterBesoinsPousses: async () => {},
}));
vi.mock("../src/lib/ctg", () => ({ ctgConfiguree: () => true, urlFonctionsCtg: () => "https://ctg.test/functions/v1" }));

const m = await import("../src/lib/publication-ctg");
const { oublierProtection } = m;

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

describe("activation d'une quête par la coordination (8/12)", () => {
  const faceA = { titre: "SDC", resume: "Aider les communes.", nature: "PROJECT", statut: "OPEN", etiquettes: [], lien_retour: "https://troistiers.space/projets/p1" } as any;
  beforeEach(() => {
    oublierProtection();
    process.env.CTG_SITE_SYNC_KEY = "k".repeat(40);
    delete process.env.BAC_A_SABLE;
  });

  it("ouverte avec la seule clé du site, jamais sans", () => {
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

describe("réunions et décisions sur la quête (changethegame#100)", () => {
  beforeEach(() => { process.env.CTG_SITE_SYNC_KEY = "k".repeat(40); delete process.env.BAC_A_SABLE; });

  it("réunion : au nom de la personne (son jeton), avec la clé du site et le ref du formulaire", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { quest_id: "q1", ref: "reunion-1", etat: "creee" } }));
    const etat = await m.planifierReunion("p1", "q1", "jeton-perso", "reunion-1",
      { titre: "Point mensuel", debut: "2027-01-15T13:00:00.000Z", duree_minutes: 60, lien_visio: null }, fx as never);
    expect(etat).toBe("creee");
    expect(appels[0]).toMatchObject({ jeton: "Bearer jeton-perso", cle: "k".repeat(40),
      corps: { action: "meeting", projet_id: "p1", quest_id: "q1", ref: "reunion-1", reunion: { titre: "Point mensuel", duree_minutes: 60 } } });
  });

  it("décision rejouée : « deja_creee » ; sans options, CTG met Pour / Contre / Abstention", async () => {
    const { fx, appels } = fauxCtg(true, () => ({ status: 200, body: { quest_id: "q1", etat: "deja_creee", decision_id: "d1" } }));
    expect(await m.lancerDecision("p1", "q1", "j", "decision-1", { titre: "Choix", options: null }, fx as never)).toBe("deja_creee");
    expect(appels[0].corps).toMatchObject({ action: "decision", decision: { titre: "Choix", options: null } });
  });

  it("sans jeton ou avec un ref invalide : rien ne part", async () => {
    const { fx, appels } = fauxCtg(true);
    await expect(m.lancerDecision("p1", "q1", null, "decision-1", { titre: "x" }, fx as never)).rejects.toMatchObject({ statut: 401 });
    await expect(m.lancerDecision("p1", "q1", "j", "pas bon !", { titre: "x" }, fx as never)).rejects.toMatchObject({ statut: 422 });
    expect(appels).toHaveLength(0);
  });

  it("refus de CTG dits en clair", async () => {
    for (const [status, attendu] of [[403, /référent/], [410, /supprimée/], [401, /reconnectez/], [422, /refuse ce contenu : titre/]] as const) {
      const { fx } = fauxCtg(true, () => ({ status, body: { error: "x", detail: "titre de 1 à 200 caractères" } }));
      const e = await m.planifierReunion("p1", "q1", "j", "r", { titre: "t", debut: "2027-01-01T10:00:00Z" }, fx as never).catch((x) => x);
      expect(m.messageGesteQuete(e)).toMatch(attendu);
    }
  });

  it("heure de Bruxelles : hiver UTC+1, été UTC+2, saisie invalide refusée", () => {
    expect(m.heureBruxelles("2027-01-15T14:00")).toBe("2027-01-15T13:00:00.000Z");
    expect(m.heureBruxelles("2027-07-15T14:00")).toBe("2027-07-15T12:00:00.000Z");
    expect(m.heureBruxelles("2027-03-28T12:00")).toBe("2027-03-28T10:00:00.000Z");
    expect(m.heureBruxelles("2027-02-30T10:00")).toBeNull();
    expect(m.heureBruxelles("demain")).toBeNull();
  });

  it("options : une par ligne, lignes vides ignorées", () => {
    expect(m.optionsDecision("  Mardi 14 h \r\n\nJeudi 10 h\n")).toEqual(["Mardi 14 h", "Jeudi 10 h"]);
    expect(m.optionsDecision("")).toEqual([]);
  });
});
