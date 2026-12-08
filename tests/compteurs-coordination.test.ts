import { beforeEach, describe, expect, it, vi } from "vitest";

const lent = { attente: 0 };
vi.mock("../src/lib/base", () => {
  const n = (v: number) => () => new Promise<number>((ok) => setTimeout(() => ok(v), lent.attente));
  const l = (k: number) => () => new Promise<unknown[]>((ok) => setTimeout(() => ok(Array(k).fill({})), lent.attente));
  return {
    nbMessagesNouveaux: n(1), nbChamps: vi.fn(() => Promise.reject(new Error("base"))), nbSalleAttente: n(2), nbQuetesAClasser: vi.fn(() => Promise.reject(new Error("base"))),
    maRevue: l(3), projetsAPublier: l(0), brouillonsAValider: l(4), nbDemandesRejoindre: n(5), nbEvolutionsAValider: n(6),
  };
});
const { compteursMenu, oublierCompteurs } = await import("../src/lib/compteurs-coordination");

describe("compteurs de la coordination", () => {
  beforeEach(() => { oublierCompteurs(); lent.attente = 0; vi.spyOn(console, "error").mockImplementation(() => {}); });
  it("compte chaque file ; une file en erreur compte 0", async () => {
    expect(await compteursMenu("a")).toEqual({ messages: 1, champs: 0, revue: 3, brouillons: 4, demandes: 5, evolutions: 6 });
  });
  it("n'attend pas une base lente, et sert le résultat à la page suivante", async () => {
    lent.attente = 100;
    expect(await compteursMenu("b", { attenteMs: 10 })).toBeNull();
    await new Promise((ok) => setTimeout(ok, 150));
    expect((await compteursMenu("b", { attenteMs: 10 }))?.brouillons).toBe(4);
  });
});
