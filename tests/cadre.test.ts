import { describe, expect, it } from "vitest";
import { lireModalites, MODELES, rubriquesRemplies } from "../src/lib/cadre";
import { TYPES_PROJET } from "../src/lib/base";

describe("cadre pour rejoindre", () => {
  it("un modèle par type de projet, complet", () => {
    expect(Object.keys(MODELES).sort()).toEqual(Object.keys(TYPES_PROJET).sort());
    for (const m of Object.values(MODELES)) expect(rubriquesRemplies(m)).toBe(9);
  });
  it("lit les rubriques en écartant les choix inconnus et les champs vides", () => {
    const f = new FormData();
    f.set("reunions", "regulieres");
    f.set("enveloppe", "beaucoup");
    f.set("type_groupe", "ferme");
    f.set("attentes", "  ");
    f.set("duree", "x".repeat(3000));
    const m = lireModalites(f);
    expect(m).toEqual({ reunions: "regulieres", type_groupe: "ferme", duree: "x".repeat(2000) });
  });
});
