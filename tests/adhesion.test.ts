import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { carteDesAcces } from "../src/lib/acces";
import { libelleAppartenance, lienEntite } from "../src/lib/appartenances";
import { parametresAdhesion } from "../src/lib/base";
import { chargerCommunaute } from "../src/lib/config";
import { adhesionDuProfil, apercuCotisation, demarrerCotisation, utiliserCode, versUtilisateur, type ProfilCtg } from "../src/lib/ctg";
import { lireDemandeAdhesion } from "../src/lib/demande-adhesion";
import { adresseCtgSure, lienAdherer, onboardingCtgActif, urlRejoindre } from "../src/lib/rejoindre";

const c = chargerCommunaute();
const GUILDE = "4964c699-4684-43a9-b508-cee21c77e24e";
const base: ProfilCtg = { email: "a@b.c", name: "A", guild_member: true, is_guild_admin: false, membership: null, badges: [] };
// Exemple du contrat de changethegame#52 (docs/adhesions-sieges.md de changethegame).
const complet: ProfilCtg = {
  ...base,
  adhesion_par: { via: "siege", formule: "adhesion", fin: "2027-12-03T10:00:00Z", se_renouvelle: false,
    siege: { destination: "tiers", paye_par: { type: "entite", entity_type: "COMPANY", entity_id: "c-9", nom: "GAL Condroz" } } },
  appartenances: [
    { entity_type: "GUILD", entity_id: "g-1", nom: "La Ferme du Bois", nature: "lieu", territoire: { id: "t1", nom: "Dinant" }, statut: "validee", referent: false, depuis: "2026-12-03T00:00:00Z", fin: null },
    { entity_type: "COMPANY", entity_id: "c-2", nom: " Atelier Dupont ", nature: "acteur_prive", territoire: null, statut: "en_attente", referent: true, depuis: null, fin: null },
    { entity_type: "GUILD", entity_id: "g-1", nom: "Doublon", nature: "lieu", territoire: null, statut: "validee", referent: false, depuis: null, fin: null },
    { entity_type: "GUILD", entity_id: "../x", nom: "Pirate", nature: "lieu", territoire: null, statut: "validee", referent: false, depuis: null, fin: null },
    { entity_type: "USER", entity_id: "u-1", nom: "Inconnu", nature: null, territoire: null, statut: "validee", referent: false, depuis: null, fin: null },
  ],
  referent_de: [{ entity_type: "COMPANY", entity_id: "c-2", nom: "Atelier Dupont", sieges: { total: 3, occupes: 2, libres: 1 }, fin: "2027-12-03T10:00:00Z", se_renouvelle: false }],
  liens: { rejoindre: `https://changethegame.xyz/rejoindre/${GUILDE}` },
};

describe("adhésion simplifiée : formule unique", () => {
  it("formule adherent (ou adhesion) → profil adherent, badge Adhérent daté, mêmes accès qu'un citoyen soutenant", () => {
    const ref = versUtilisateur({ ...base, membership: { active: true, plan_code: "citoyen", current_period_end: "2099-01-01T00:00:00Z" } }, c);
    for (const code of ["adherent", "adhesion"]) {
      const u = versUtilisateur({ ...base, membership: { active: true, plan_code: code, current_period_end: "2099-01-01T00:00:00Z" } }, c);
      expect(u.profil).toBe("adherent");
      expect(u.badges).toContainEqual({ id: "adherent", expire_le: "2099-01-01T00:00:00Z" });
      expect(carteDesAcces(c, u).map((e) => [e.id, e.niveau])).toEqual(carteDesAcces(c, ref).map((e) => [e.id, e.niveau]));
    }
  });
  it("une ancienne formule en cours reste reconnue", () => {
    expect(versUtilisateur({ ...base, membership: { active: true, plan_code: "lieu_moins_20", current_period_end: null } }, c).profil).toBe("lieu");
  });
});

describe("profil étendu de ChangeTheGame (#52)", () => {
  it("champs null ou absents = inconnus : rien de plus, et l'adhésion se lit toujours dans membership", () => {
    expect(adhesionDuProfil(base)).toEqual({});
    const u = versUtilisateur({ ...base, membership: { active: true, plan_code: "adherent", current_period_end: null }, adhesion_par: null, appartenances: null, referent_de: null }, c);
    expect(u.adhesion).toBeUndefined();
    expect(u.appartenances).toBeUndefined();
    expect(u.badges.some((b) => b.id === "adherent")).toBe(true);
  });
  it("liste reçue vide : connue et vide", () => {
    expect(adhesionDuProfil({ ...base, appartenances: [], referent_de: [] })).toEqual({ appartenances: [], referent: [] });
  });
  it("lit l'exemple du contrat, écarte les entités mal formées et les doublons", () => {
    const r = adhesionDuProfil(complet);
    expect(r.adhesion).toEqual({ via: "siege", fin: "2027-12-03T10:00:00Z", se_renouvelle: false,
      siege: { destination: "tiers", paye_par: { nom: "GAL Condroz", entite: { id: "c-9", ctg: "COMPANY", nom: "GAL Condroz" } } } });
    expect(r.appartenances).toEqual([
      { id: "g-1", ctg: "GUILD", nom: "La Ferme du Bois", nature: "lieu", statut: "validee", referent: false, depuis: "2026-12-03T00:00:00Z", fin: null, territoire: { id: "t1", nom: "Dinant" } },
      { id: "c-2", ctg: "COMPANY", nom: "Atelier Dupont", nature: "acteur_prive", statut: "en_attente", referent: true, depuis: null, fin: null },
    ]);
    expect(r.referent).toEqual([{ entite: { id: "c-2", ctg: "COMPANY", nom: "Atelier Dupont" }, total: 3, occupes: 2, libres: 1, fin: "2027-12-03T10:00:00Z", se_renouvelle: false }]);
    expect(r.lien_rejoindre).toBe(`https://changethegame.xyz/rejoindre/${GUILDE}`);
  });
  it("catégorie d'appartenance de la guilde : libellé à la place de la nature, couleur gardée si sûre", () => {
    const a = (categorie: unknown) => ({ entity_type: "GUILD", entity_id: "g-1", nom: "La Ferme", nature: "lieu", territoire: null,
      statut: "validee" as const, referent: false, depuis: null, fin: null, categorie: categorie as never });
    const [x] = adhesionDuProfil({ ...base, appartenances: [a({ id: "k1", nom: "Lieux", couleur: "#22c55e" })] }).appartenances!;
    expect(x.categorie).toEqual({ id: "k1", nom: "Lieux", couleur: "#22c55e" });
    expect(libelleAppartenance(x)).toBe("Lieux");
    const [y] = adhesionDuProfil({ ...base, appartenances: [a({ id: "k1", nom: "Lieux", couleur: "red;background:url(x)" })] }).appartenances!;
    expect(y.categorie).toEqual({ id: "k1", nom: "Lieux" });
    const [z] = adhesionDuProfil({ ...base, appartenances: [a(null)] }).appartenances!; // base de CTG pas encore à jour
    expect(z.categorie).toBeUndefined();
    expect(libelleAppartenance(z)).toBe("Lieu");
  });
  it("siège offert par une personne ; lien « Rejoindre » hors ChangeTheGame écarté", () => {
    const r = adhesionDuProfil({ ...base, adhesion_par: { via: "siege", formule: null, fin: null, se_renouvelle: true,
      siege: { destination: "tiers", paye_par: { type: "personne", nom: "Marie" } } }, liens: { rejoindre: "https://pirate.example/rejoindre" } });
    expect(r.adhesion?.siege).toEqual({ destination: "tiers", paye_par: { nom: "Marie" } });
    expect(r.lien_rejoindre).toBeUndefined();
  });
  it("lien d'un badge : fiche du lieu sur le site si le nom correspond, sinon ChangeTheGame", () => {
    const [lieu, orga] = adhesionDuProfil(complet).appartenances!;
    expect(lienEntite(lieu, new Map([["la ferme du bois", "ferme-du-bois"]]))).toEqual({ href: "/lieux/ferme-du-bois", surSite: true });
    expect(lienEntite(lieu, new Map())).toEqual({ href: "https://changethegame.xyz/guilds/g-1", surSite: false });
    expect(lienEntite(orga, new Map([["atelier dupont", "x"]])).href).toBe("https://changethegame.xyz/companies/c-2");
  });
  it("recopie dans la base : un champ inconnu n'est pas touché", () => {
    const u = adhesionDuProfil(complet);
    const p = parametresAdhesion("p", u);
    expect(p.p_appartenances?.[0]).toEqual({ ctg: "GUILD", id: "g-1", nom: "La Ferme du Bois", nature: "lieu", statut: "validee", referent: false,
      territoire_id: "t1", territoire_nom: "Dinant", depuis: "2026-12-03T00:00:00Z", fin: null });
    expect(p.p_payeur).toEqual({ type: "entite", ctg: "COMPANY", id: "c-9", nom: "GAL Condroz", destination: "tiers", fin: "2027-12-03T10:00:00Z" });
    expect(p.p_payeur_connu).toBe(true);
    expect(parametresAdhesion("p", {})).toEqual({ p_personne: "p", p_appartenances: null, p_payeur: null, p_payeur_connu: false });
  });
});

describe("page « Rejoindre » de ChangeTheGame (interrupteur ONBOARDING_CTG)", () => {
  const avant = { ...process.env };
  afterEach(() => { process.env = { ...avant }; });
  const site = new URL("https://new.troistiers.space/adherer");

  it("éteint par défaut : on reste sur /adherer", () => {
    delete process.env.ONBOARDING_CTG;
    process.env.CTG_GUILD_ID = GUILDE;
    expect(onboardingCtgActif()).toBe(false);
    expect(lienAdherer(site)).toBe("/adherer");
  });
  it("allumé : la page « Rejoindre », retour sur /adherer/retour", () => {
    process.env.ONBOARDING_CTG = "true";
    process.env.CTG_GUILD_ID = GUILDE;
    delete process.env.SITE_URL;
    const u = new URL(lienAdherer(site));
    expect(`${u.origin}${u.pathname}`).toBe(`https://changethegame.xyz/rejoindre/${GUILDE}`);
    expect(u.searchParams.get("retour")).toBe("https://new.troistiers.space/adherer/retour?onboarding=1");
  });
  it("liens.rejoindre du profil l'emporte ; retour choisi ; http omis ; adresse hors CTG ignorée", () => {
    process.env.CTG_GUILD_ID = GUILDE;
    const u = new URL(urlRejoindre("https://new.troistiers.space", "https://changethegame.xyz/rejoindre/autre", "/membre?onglet=compte")!);
    expect(u.pathname).toBe("/rejoindre/autre");
    expect(u.searchParams.get("retour")).toBe("https://new.troistiers.space/membre?onglet=compte");
    expect(new URL(urlRejoindre("http://localhost:4321")!).searchParams.has("retour")).toBe(false);
    expect(new URL(urlRejoindre("https://x.space", "https://pirate.example/r")!).pathname).toBe(`/rejoindre/${GUILDE}`);
    process.env.CTG_GUILD_ID = "pas-une-guilde";
    expect(urlRejoindre("https://x.space")).toBeNull();
  });
  it("jeton d'un siège : passé à la page « Rejoindre » (?siege=)", () => {
    process.env.CTG_GUILD_ID = GUILDE;
    const u = new URL(urlRejoindre("https://new.troistiers.space", null, undefined, "ABCD-EFGH-JKMN")!);
    expect(u.searchParams.get("siege")).toBe("ABCD-EFGH-JKMN");
    expect(new URL(urlRejoindre("https://x.space", null, undefined, "<x>")!).searchParams.has("siege")).toBe(false);
  });
  it("seules les adresses de ChangeTheGame sont suivies", () => {
    expect(adresseCtgSure("https://changethegame.xyz/rejoindre/x")).toBe("https://changethegame.xyz/rejoindre/x");
    expect(adresseCtgSure("https://pirate.example/")).toBeNull();
    expect(adresseCtgSure("javascript:alert(1)")).toBeNull();
  });
});

describe("paiement direct depuis /adherer", () => {
  const form = (champs: Record<string, string>) => { const f = new FormData(); for (const [k, v] of Object.entries(champs)) f.set(k, v); return f; };
  it("sièges offerts, renouvellement seulement si coché, code solidaire", () => {
    expect(lireDemandeAdhesion(form({ profil: "adherent", plan_code: "adhesion", seats_tiers: "2" }), c))
      .toEqual({ profil: "adherent", demande: { plan_code: "adhesion", seats_tiers: 2 } });
    expect(lireDemandeAdhesion(form({ profil: "adherent", plan_code: "adhesion", seats_tiers: "0", auto_renew: "oui", solidarity_code: " solid-26 " }), c))
      .toEqual({ profil: "adherent", demande: { plan_code: "adhesion", seats_tiers: 0, auto_renew: true, solidarity_code: "SOLID-26" } });
    expect(lireDemandeAdhesion(form({ profil: "adherent", plan_code: "adhesion", seats_tiers: "-1" }), c)).toMatchObject({ erreur: "quantites" });
    expect(lireDemandeAdhesion(form({ profil: "adherent", plan_code: "adhesion", solidarity_code: "<script>" }), c)).toMatchObject({ erreur: "solidaire_invalide" });
    expect(lireDemandeAdhesion(form({ profil: "citoyen", plan_code: "citoyen" }), c)).toMatchObject({ erreur: "formule" });
  });

  let reponse: { status: number; body: unknown };
  const appels: unknown[] = [];
  beforeEach(() => {
    process.env.CTG_ISSUER = "https://ctg.example/auth/v1";
    process.env.CTG_GUILD_ID = GUILDE;
    appels.length = 0;
    vi.stubGlobal("fetch", async (_u: string, init: RequestInit) => {
      appels.push(JSON.parse(String(init.body ?? "{}")));
      return new Response(JSON.stringify(reponse.body), { status: reponse.status });
    });
  });
  afterEach(() => vi.unstubAllGlobals());
  it("aperçu du montant (preview) sans rien réserver", async () => {
    reponse = { status: 200, body: { amount_cents: 30000, renewal_cents: 30000, currency: "eur" } };
    expect(await apercuCotisation("J", { plan_code: "adhesion", seats_tiers: 2 })).toEqual({ montant: 30000, renouvellement: 30000, devise: "EUR" });
    expect(appels[0]).toEqual({ guild_id: GUILDE, plan_code: "adhesion", seats_tiers: 2, preview: true });
  });
  it("erreurs portées par un code", async () => {
    for (const [code, attendu] of [["solidarity_invalid", "solidaire_invalide"], ["solidarity_exhausted", "solidaire_epuise"], ["already_member", "deja_adherent"], ["own_seat_needed", "propre_siege"]]) {
      reponse = { status: 400, body: { error: "x", code } };
      await expect(demarrerCotisation("J", { plan_code: "adherent" }, "https://x/retour")).rejects.toMatchObject({ code: attendu });
    }
  });
  it("jeton d'accès : ancien code compatible", async () => {
    reponse = { status: 200, body: { ok: true, plan_code: "lieu_moins_20" } };
    expect(await utiliserCode("J", "ABCD-EFGH-JKMN")).toEqual({ etat: "active" });
  });
});
