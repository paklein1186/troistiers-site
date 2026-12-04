import { describe, expect, it } from "vitest";
import { RUBRIQUES, situer } from "../src/lib/navigation";

describe("navigation en rubriques et onglets", () => {
  it("six rubriques, Faire réseau en premier dans la rubrique Lieux, puis la carte", () => {
    expect(RUBRIQUES.map((r) => r.libelle)).toEqual(["Accompagner", "Lieux", "Apprendre", "Projets", "Actualités", "Trois-Tiers"]);
    expect(RUBRIQUES.find((r) => r.id === "lieux")!.onglets.slice(0, 2).map((o) => o.href)).toEqual(["/faire-reseau", "/carte"]);
  });
  it("situe les pages : onglet exact, sous-page, fiche rattachée", () => {
    const cas: [string, string | null, string | null][] = [
      ["/carte", "lieux", "/carte"], ["/lieux/presenter", "lieux", "/lieux/presenter"], ["/lieux/abc-123", "lieux", "/carte"],
      ["/observatoire", "lieux", "/observatoire"], ["/projets/1f2e", "projets", "/projets"], ["/missions", "projets", "/projets"],
      ["/association", "trois-tiers", "/association"], ["/agenda/", "apprendre", "/agenda"], ["/savoirs/106", "apprendre", "/savoirs"], ["/instruments", "accompagner", "/instruments"],
      ["/actualites/cp-20261126-52", "actualites", "/actualites"], ["/actualites/opportunites", "actualites", "/actualites/opportunites"],
      ["/", null, null], ["/membre", null, null], ["/adherer", null, null],
    ];
    for (const [chemin, rubrique, onglet] of cas) {
      const s = situer(chemin);
      expect([chemin, s?.rubrique.id ?? null, s?.onglet ?? null]).toEqual([chemin, rubrique, onglet]);
    }
  });
  it("chaque onglet n'appartient qu'à une rubrique", () => {
    const tous = RUBRIQUES.flatMap((r) => r.onglets.map((o) => o.href));
    expect(new Set(tous).size).toBe(tous.length);
  });
});
