import { describe, expect, it } from "vitest";
import { RUBRIQUES, situer } from "../src/lib/navigation";

describe("navigation en rubriques et onglets", () => {
  it("sept rubriques dans l'ordre de la review d'Eveline (10/12), Lieux en premier", () => {
    expect(RUBRIQUES.map((r) => r.libelle)).toEqual(["Lieux", "Accompagner", "Apprendre", "Outils partagés", "Actualités", "Trois-Tiers", "Contact"]);
    expect(RUBRIQUES[0].onglets.map((o) => o.href)).toEqual(["/carte", "/lieux-a-soutenir", "/lieux/presenter", "/observatoire"]);
  });
  it("situe les pages : onglet exact, sous-page, fiche rattachée", () => {
    const cas: [string, string | null, string | null][] = [
      ["/carte", "lieux", "/carte"], ["/lieux/presenter", "lieux", "/lieux/presenter"], ["/lieux/abc-123", "lieux", "/carte"],
      ["/observatoire", "lieux", "/observatoire"], ["/projets/1f2e", "trois-tiers", "/projets"], ["/missions", "trois-tiers", "/projets"],
      ["/association", "trois-tiers", "/association"], ["/agenda/", "evenements", "/agenda"], ["/tiers-a-tiers/x", "apprendre", "/savoirs"], ["/faire-reseau", "outils", "/faire-reseau"], ["/contact", "contact", "/contact"], ["/accompagner/accompagnants", "trois-tiers", "/accompagner/accompagnants"], ["/ressources", "apprendre", "/savoirs"], ["/savoirs/106", "apprendre", "/savoirs"], ["/instruments", "accompagner", "/instruments"],
      ["/actualites/cp-20261126-52", "evenements", "/actualites"], ["/actualites/opportunites", "outils", "/actualites/opportunites"], ["/actualites/capitalisation", "apprendre", "/actualites/capitalisation"],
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
  it("un compte rendu Tiers à Tiers est rangé dans les Savoirs (H9)", () => {
    expect(situer("/tiers-a-tiers/jachere")).toMatchObject({ rubrique: { id: "apprendre" }, onglet: "/savoirs" });
    expect(situer("/tiers-a-tiers")).toMatchObject({ rubrique: { id: "evenements" } });
  });
});
