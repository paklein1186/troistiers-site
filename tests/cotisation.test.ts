import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { resolve } from "node:path";
import { chargerCommunaute } from "../src/lib/config";
import { cheminInterne, chiffrer, dechiffrer } from "../src/lib/jetons";
import { confirmerCotisation, jetonsValides, listerCodes } from "../src/lib/ctg";

const SECRET = "x".repeat(40);
const c = chargerCommunaute(resolve(process.cwd(), "communaute.yaml"));

describe("jetons chiffrés dans le cookie", () => {
  const j = { acces: "jeton-acces", renouvellement: "jeton-renouv", expire_a: 123 };

  it("se relisent avec le bon secret", () => {
    expect(dechiffrer(chiffrer(j, SECRET), SECRET)).toEqual(j);
  });
  it("ne sont pas lisibles en clair", () => {
    expect(chiffrer(j, SECRET)).not.toContain("jeton-acces");
    expect(Buffer.from(chiffrer(j, SECRET).split(".")[2], "base64url").toString()).not.toContain("jeton");
  });
  it("sont refusés si modifiés ou avec un autre secret", () => {
    const v = chiffrer(j, SECRET);
    const [iv, tag, corps] = v.split(".");
    const corpsModifie = Buffer.from(corps, "base64url");
    corpsModifie[0] ^= 1;
    expect(dechiffrer(`${iv}.${tag}.${corpsModifie.toString("base64url")}`, SECRET)).toBeNull();
    expect(dechiffrer(v, "y".repeat(40))).toBeNull();
    expect(dechiffrer("n'importe quoi", SECRET)).toBeNull();
  });
});

describe("retour après connexion", () => {
  it("accepte un chemin du site", () => {
    expect(cheminInterne("/adherer")).toBe("/adherer");
    expect(cheminInterne("/membre?adhesion=ok")).toBe("/membre?adhesion=ok");
  });
  it("ramène sur la saisie d'un code, code compris", () => {
    expect(cheminInterne("/code?c=ABCD-EFGH-JKMN")).toBe("/code?c=ABCD-EFGH-JKMN");
  });
  it("refuse une adresse extérieure", () => {
    for (const v of ["https://pirate.example", "//pirate.example", "/\\pirate.example", "javascript:alert(1)", "", null])
      expect(cheminInterne(v)).toBe("/membre");
  });
});

describe("aucun prix dans le site (point 2 de l'audit du 3/12)", () => {
  it("communaute.yaml ne porte plus de cotisation, de formules à vendre ni de correspondances de formules", () => {
    expect(Object.values(c.profils).some((p) => "cotisation" in p)).toBe(false);
    expect("correspondances_ctg" in c).toBe(false);
  });
});

describe("appels à ChangeTheGame pour la cotisation", () => {
  const appels: { url: string; init: RequestInit }[] = [];
  let reponses: { status: number; body: unknown }[] = [];

  beforeEach(() => {
    appels.length = 0;
    vi.stubEnv("CTG_ISSUER", "https://ctg.example/auth/v1");
    vi.stubEnv("CTG_FUNCTIONS_URL", "");
    vi.stubEnv("CTG_GUILD_ID", "4964c699-4684-43a9-b508-cee21c77e24e");
    vi.stubEnv("CTG_CLIENT_ID", "client-test");
    vi.stubGlobal("fetch", async (url: string, init: RequestInit = {}) => {
      appels.push({ url: String(url), init });
      if (String(url).includes("/.well-known/"))
        return new Response(JSON.stringify({ authorization_endpoint: "https://ctg.example/a", token_endpoint: "https://ctg.example/token" }), { status: 200 });
      const r = reponses.shift() ?? { status: 500, body: {} };
      return new Response(JSON.stringify(r.body), { status: r.status });
    });
  });
  afterEach(() => {
    vi.unstubAllEnvs();
    vi.unstubAllGlobals();
  });

  it("confirme au retour de Stripe", async () => {
    reponses = [{ status: 200, body: { ok: true, current_period_end: "2027-11-19" } }];
    expect(await confirmerCotisation("J", "cs_test_123456789012")).toBe("active");
    expect(JSON.parse(String(appels[0].init.body))).toEqual({ guild_id: "4964c699-4684-43a9-b508-cee21c77e24e", session_id: "cs_test_123456789012" });
    reponses = [{ status: 200, body: { ok: false, pending: true } }];
    expect(await confirmerCotisation("J", "cs_test_123456789012")).toBe("attente");
    reponses = [{ status: 403, body: { error: "This payment does not belong to you." } }];
    expect(await confirmerCotisation("J", "cs_test_123456789012")).toBe("erreur");
  });

  it("garde un jeton encore valable, renouvelle un jeton expiré", async () => {
    const valable = { acces: "A", renouvellement: "R", expire_a: Date.now() + 10 * 60_000 };
    expect(await jetonsValides(valable)).toBe(valable);
    expect(appels).toHaveLength(0);

    reponses = [{ status: 200, body: { access_token: "A2", expires_in: 3600 } }];
    const neuf = await jetonsValides({ acces: "A", renouvellement: "R", expire_a: Date.now() - 1 });
    expect(neuf?.acces).toBe("A2");
    expect(neuf?.renouvellement).toBe("R"); // CTG n'a pas renvoyé de nouveau jeton de renouvellement : on garde l'ancien
    const demande = appels.find((x) => x.url === "https://ctg.example/token")!;
    expect(String(demande.init.body)).toContain("grant_type=refresh_token");

    expect(await jetonsValides({ acces: "A", expire_a: Date.now() - 1 })).toBeNull(); // rien pour renouveler : se reconnecter
    expect(await jetonsValides(null)).toBeNull();
  });

  it("liste les codes achetés pour la guilde", async () => {
    const code = { code: "ABCD-EFGH-JKMN", slot: "small_place", plan_code: "lieu_moins_20", valid_until: "2027-11-19T00:00:00Z", used: false, used_at: null };
    reponses = [{ status: 200, body: { codes: [code] } }];
    expect(await listerCodes("J")).toEqual([code]);
    expect(appels[0].url).toBe("https://ctg.example/functions/v1/guild-membership-codes?guild_id=4964c699-4684-43a9-b508-cee21c77e24e");
    expect(appels[0].init.method).toBe("GET");
    reponses = [{ status: 500, body: {} }];
    await expect(listerCodes("J")).rejects.toThrow();
  });
});
