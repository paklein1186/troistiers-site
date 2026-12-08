import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { estCoordination, oublierCoordination } from "../src/lib/coordination";

describe("espace coordination : qui y entre", () => {
  beforeEach(() => { process.env.TT_BASE_URL = "https://base.test"; process.env.TT_BASE_SERVICE_KEY = "cle-test"; oublierCoordination(); });
  afterEach(() => { delete process.env.TT_BASE_URL; delete process.env.TT_BASE_SERVICE_KEY; });

  it("suit la base : badge Coordination", async () => {
    expect(await estCoordination("a", false, async () => true)).toBe(true);
    expect(await estCoordination("b", true, async () => false)).toBe(false);
  });
  it("sans personne connue : repli", async () => {
    expect(await estCoordination(null, true, async () => false)).toBe(true);
  });
  it("fonction absente de la base (migration pas appliquée) : repli", async () => {
    const absente = async () => { throw Object.assign(new Error("absente"), { code: "PGRST202" }); };
    expect(await estCoordination("c", true, absente)).toBe(true);
    expect(await estCoordination("d", false, absente)).toBe(false);
  });
  it("base trop lente : repli, sans garder la réponse", async () => {
    const lente = () => new Promise<boolean>((ok) => setTimeout(() => ok(true), 200));
    expect(await estCoordination("e", false, lente, 20)).toBe(false);
    expect(await estCoordination("e", false, async () => true)).toBe(true);
  });
  it("garde la réponse une minute", async () => {
    let appels = 0;
    const lire = async () => { appels++; return true; };
    await estCoordination("f", false, lire);
    await estCoordination("f", false, lire);
    expect(appels).toBe(1);
  });
});
