import { describe, expect, it } from "vitest";
import { plusProches, rapprocherChamps, reperes, ressemblance, sujet } from "../src/lib/rapprochement-champs";

describe("rapprochement des doublons (le pont, point 3)", () => {
  it("le sujet ignore les mots génériques, les accents et les pluriels", () => {
    expect(sujet("Mission : Schémas de développement communaux")).toEqual(sujet("GT schéma développement communal"));
  });

  it("lit le lieu et la commune d'un titre du Pilote", () => {
    expect(reperes("La Briktrie · Modèle économique (Ottignies)")).toEqual({ lieu: "briktrie", commune: "ottignies" });
    expect(reperes("Accompagnement · Le Pavé · Gouvernance")).toEqual({ lieu: "pave", commune: null });
    expect(reperes("Pivot stratégique")).toEqual({ lieu: null, commune: null });
  });

  it("même sujet : score haut ; sujets différents : rien", () => {
    expect(ressemblance("Schémas de développement communaux", "GT Schémas de développement communal").score).toBeGreaterThanOrEqual(0.9);
    expect(ressemblance("Schémas de développement communaux", "Réseaux européens").score).toBe(0);
  });

  it("le même lieu rapproche deux titres qui parlent autrement", () => {
    const r = ressemblance("La Briktrie · Modèle économique (Ottignies)", "Accompagnement · La Briktrie · Business plan");
    expect(r.raisons).toContain("même lieu");
    expect(r.score).toBeGreaterThanOrEqual(0.25);
  });

  it("ne propose rien sous le seuil, et le plus proche d'abord", () => {
    const projets = [{ id: "a", titre: "Réseaux européens" }, { id: "b", titre: "Schémas de développement communaux" }, { id: "c", titre: "Schémas communaux" }];
    const s = plusProches("SDC : schémas de développement communaux", projets);
    expect(s.map((x) => x.cible.id)).toEqual(["b", "c"]);
    expect(plusProches("Tiers-lieux en maison de repos", projets)).toEqual([]);
  });

  it("champs : projet suggéré seulement sans suggestion du Pilote ; jumeaux entre champs", () => {
    const champs = [
      { id: "1", titre: "Schémas de développement communaux", provenance: "pilote", suggestion: null },
      { id: "2", titre: "Quête SDC · schémas de développement communaux", provenance: "ctg", suggestion: null },
      { id: "3", titre: "Réseaux européens", provenance: "pilote", suggestion: "x" },
    ];
    const r = rapprocherChamps(champs, [{ id: "p", titre: "Réseaux européens Erasmus" }]);
    expect(r.get("1")!.jumeaux.map((j) => j.cible.id)).toEqual(["2"]);
    expect(r.get("3")!.projet).toBeNull();
    expect(r.get("1")!.projet).toBeNull();
  });
});

describe("garde-fou", () => {
  it("un seul mot en commun entre titres de plusieurs mots ne suffit pas", () => {
    expect(ressemblance("Cartographie des lieux de test", "Ancienne mission de test").score).toBeLessThan(0.5);
  });
});
