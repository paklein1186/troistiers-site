import { describe, expect, it } from "vitest";
import { moitie } from "../src/lib/floute";

describe("moitie", () => {
  it("garde la première moitié, coupée sur un mot", () => {
    const t = "Les lieux nourriciers apprennent à financer leurs chantiers avec les communes voisines.";
    const m = moitie(t);
    expect(t.startsWith(m)).toBe(true);
    expect(m.length).toBeLessThanOrEqual(t.length / 2);
    expect(t[m.length]).toMatch(/[ ,]/);
  });
  it("ne renvoie rien d'un texte trop court", () => {
    expect(moitie("a")).toBe("");
  });
});
