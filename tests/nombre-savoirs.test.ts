import { describe, expect, it } from "vitest";
import { nombreSavoirs } from "../src/lib/nombre-savoirs";

describe("nombre de savoirs (15/12)", () => {
  it("ajoute les fiches de capitalisation au total", async () => {
    const sans = await nombreSavoirs(async () => [], true);
    const avec = await nombreSavoirs(async () => [{}, {}, {}], true);
    expect(avec.fiches).toBe(3);
    expect(avec.total).toBe(sans.total + 3);
  });
  it("compte sans les fiches si la base ne répond pas, ou si les actualités sont coupées", async () => {
    const base = (await nombreSavoirs(async () => [], true)).total;
    expect((await nombreSavoirs(async () => { throw new Error("hors ligne"); }, true)).total).toBe(base);
    expect((await nombreSavoirs(async () => [{}], false)).total).toBe(base);
  });
});
