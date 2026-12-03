import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { carteDesAcces } from "../src/lib/acces";
import { lienEntite } from "../src/lib/appartenances";
import { parametresAdhesion } from "../src/lib/base";
import { chargerCommunaute } from "../src/lib/config";
import { adhesionDuProfil, utiliserCode, versUtilisateur, type ProfilCtg } from "../src/lib/ctg";
import { adresseCtgSure, lienAdherer, onboardingCtgActif, urlRejoindre } from "../src/lib/rejoindre";

const c = chargerCommunaute();
const GUILDE = "4964c699-4684-43a9-b508-cee21c77e24e";
const base: ProfilCtg = { email: "a@b.c", name: "A", guild_member: true, is_guild_admin: false, membership: null, badges: [] };
const lieu = { id: "g-1", ctg: "GUILD" as const, type: "lieu", nom: "La Ferme du Bois", space2_id: "ferme-du-bois" };
const gal = { id: "c-9", ctg: "COMPANY" as const, type: "partenaire_territorial", nom: "GAL Condroz" };

describe("adhésion simplifiée : formule unique", () => {
  it("formule adherent → profil adherent, badge Adhérent daté, mêmes accès qu'un citoyen soutenant", () => {
    const u = versUtilisateur({ ...base, membership: { active: true, plan_code: "adherent", current_period_end: "2099-01-01T00:00:00Z" } }, c);
    const ref = versUtilisateur({ ...base, membership: { active: true, plan_code: "citoyen", current_period_end: "2099-01-01T00:00:00Z" } }, c);
    expect(u.profil).toBe("adherent");
    expect(u.badges).toContainEqual({ id: "adherent", expire_le: "2099-01-01T00:00:00Z" });
    expect(carteDesAcces(c, u).map((e) => [e.id, e.niveau])).toEqual(carteDesAcces(c, ref).map((e) => [e.id, e.niveau]));
  });
  it("une ancienne formule en cours reste reconnue", () => {
    expect(versUtilisateur({ ...base, membership: { active: true, plan_code: "lieu_moins_20", current_period_end: null } }, c).profil).toBe("lieu");
  });
});

describe("badges d'appartenance, payeur et sièges (champs facultatifs de guild-member-profile)", () => {
  it("champs absents ou nuls : rien de plus", () => {
    expect(adhesionDuProfil(base)).toEqual({});
    expect(adhesionDuProfil({ ...base, appartenances: null, siege: null, referent: null })).toEqual({});
  });
  it("garde les entités bien formées, sans doublon", () => {
    const r = adhesionDuProfil({ ...base,
      appartenances: [
        { entite: lieu, statut: "confirme" }, { entite: lieu, statut: "confirme" },
        { entite: { id: "c-2", ctg: "COMPANY", type: "entreprise", nom: " Atelier Dupont " }, statut: "en_attente" },
        { entite: { id: "../x", ctg: "GUILD", type: "lieu", nom: "Pirate" }, statut: "confirme" },
        { entite: { id: "g-3", ctg: "AUTRE" as never, type: "lieu", nom: "Inconnu" }, statut: "confirme" },
        { entite: { id: "g-4", ctg: "GUILD", type: "lieu", nom: "Sans statut" }, statut: "valide" as never },
      ],
      siege: { payeur: gal, destination: "tiers", fin: "2027-12-03T00:00:00Z" },
      referent: [{ entite: gal, sieges: { payes: 11, occupes: 4, fin: "2027-12-03" }, espace_url: "https://pirate.example/x" }],
    });
    expect(r.appartenances).toEqual([{ ...lieu, statut: "confirme" }, { id: "c-2", ctg: "COMPANY", type: "entreprise", nom: "Atelier Dupont", statut: "en_attente" }]);
    expect(r.payeur).toEqual({ ...gal, destination: "tiers", fin: "2027-12-03T00:00:00Z" });
    expect(r.referent).toEqual([{ entite: gal, payes: 11, occupes: 4, fin: "2027-12-03" }]); // adresse hors CTG écartée
  });
  it("versUtilisateur les reprend", () => {
    const u = versUtilisateur({ ...base, appartenances: [{ entite: lieu, statut: "confirme" }] }, c);
    expect(u.appartenances?.[0].nom).toBe("La Ferme du Bois");
  });
  it("lien d'un badge : fiche du lieu sur le site si elle existe, sinon ChangeTheGame", () => {
    expect(lienEntite(lieu, new Set(["ferme-du-bois"]))).toEqual({ href: "/lieux/ferme-du-bois", surSite: true });
    expect(lienEntite(lieu, new Set())).toEqual({ href: "https://changethegame.xyz/guilds/g-1", surSite: false });
    expect(lienEntite(gal, new Set()).href).toBe("https://changethegame.xyz/companies/c-9");
  });
  it("recopie dans la base : un champ absent n'est pas touché", () => {
    const u = adhesionDuProfil({ ...base, appartenances: [{ entite: lieu, statut: "confirme" }] });
    expect(parametresAdhesion("p", u, { appartenances: true, siege: false })).toEqual({
      p_personne: "p", p_appartenances: [{ ...lieu, statut: "confirme" }], p_payeur: null, p_payeur_connu: false,
    });
    expect(parametresAdhesion("p", {}, { appartenances: false, siege: true })).toMatchObject({ p_appartenances: null, p_payeur: null, p_payeur_connu: true });
  });
});

describe("onboarding de ChangeTheGame (interrupteur ONBOARDING_CTG)", () => {
  const avant = { ...process.env };
  afterEach(() => { process.env = { ...avant }; });
  const site = new URL("https://new.troistiers.space/adherer");

  it("éteint par défaut : on reste sur /adherer", () => {
    delete process.env.ONBOARDING_CTG;
    process.env.CTG_GUILD_ID = GUILDE;
    expect(onboardingCtgActif()).toBe(false);
    expect(lienAdherer(site)).toBe("/adherer");
  });
  it("allumé : la page « Je veux rejoindre », retour sur /adherer/retour", () => {
    process.env.ONBOARDING_CTG = "true";
    process.env.CTG_GUILD_ID = GUILDE;
    delete process.env.SITE_URL;
    const u = new URL(lienAdherer(site));
    expect(`${u.origin}${u.pathname}`).toBe(`https://changethegame.xyz/rejoindre/${GUILDE}`);
    expect(u.searchParams.get("retour")).toBe("https://new.troistiers.space/adherer/retour?onboarding=1");
  });
  it("retour en http omis ; sans guilde valable, /adherer", () => {
    process.env.ONBOARDING_CTG = "true";
    process.env.CTG_GUILD_ID = GUILDE;
    expect(new URL(urlRejoindre("http://localhost:4321")!).searchParams.has("retour")).toBe(false);
    process.env.CTG_GUILD_ID = "pas-une-guilde";
    expect(lienAdherer(site)).toBe("/adherer");
  });
  it("seules les adresses de ChangeTheGame sont suivies", () => {
    expect(adresseCtgSure("https://changethegame.xyz/rejoindre/x/representer")).toBe("https://changethegame.xyz/rejoindre/x/representer");
    expect(adresseCtgSure("https://pirate.example/")).toBeNull();
    expect(adresseCtgSure("javascript:alert(1)")).toBeNull();
  });
});

describe("jeton d'accès : siège offert à un tiers", () => {
  let reponse: { status: number; body: unknown };
  beforeEach(() => {
    process.env.CTG_ISSUER = "https://ctg.example/auth/v1";
    vi.stubGlobal("fetch", async () => new Response(JSON.stringify(reponse.body), { status: reponse.status }));
  });
  afterEach(() => vi.unstubAllGlobals());
  it("renvoie la destination et l'étape « qui je représente »", async () => {
    reponse = { status: 200, body: { ok: true, destination: "tiers", etape_url: "https://changethegame.xyz/rejoindre/g/representer" } };
    expect(await utiliserCode("J", "ABCD-EFGH-JKMN")).toEqual({ etat: "active", destination: "tiers", etape_url: "https://changethegame.xyz/rejoindre/g/representer" });
  });
  it("ancien code (réponse sans destination) : compatible", async () => {
    reponse = { status: 200, body: { ok: true, plan_code: "lieu_moins_20" } };
    expect(await utiliserCode("J", "ABCD-EFGH-JKMN")).toEqual({ etat: "active" });
  });
});
