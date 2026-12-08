import { describe, expect, it } from "vitest";
import { enProfil, estIdPersonne, nomDansProjets, projetsDePersonne } from "../src/lib/personnes-ctg";

const U = "11111111-1111-4111-8111-111111111111";
const projets = [
  { id: "p1", titre: "Schémas communaux", lead: { id: U, nom: "P-A" }, personnes: [] },
  { id: "p2", titre: "Assemblée", lead: { id: "autre", nom: "X" }, personnes: [{ id: U, nom: "Pierre-Alexandre", role: "Membre d'équipe" }] },
  { id: "p3", titre: "Bâtiment", lead: null, personnes: [{ id: "autre", nom: "Y", role: "Tâches" }] },
] as any;

describe("carte d'une personne", () => {
  it("projets où la personne apparaît, pilotage d'abord", () => {
    expect(projetsDePersonne(projets, U)).toEqual([
      { id: "p1", titre: "Schémas communaux", role: "Pilotage" },
      { id: "p2", titre: "Assemblée", role: "Membre d'équipe" },
    ]);
    expect(projetsDePersonne(projets, "inconnue")).toEqual([]);
    expect(nomDansProjets(projets, U)).toBe("P-A");
  });

  it("profil : textes bornés, photo https seulement", () => {
    expect(enProfil({ name: " P-A ", headline: "", bio: "x".repeat(2000), avatar_url: "javascript:alert(1)", location: "Dinant" }))
      .toEqual({ nom: "P-A", accroche: null, presentation: "x".repeat(1200), photo: null, lieu: "Dinant" });
    expect(enProfil({ avatar_url: "https://img.example/a.png" })?.photo).toBe("https://img.example/a.png");
    expect(enProfil(undefined)).toBeNull();
    expect(estIdPersonne(U)).toBe(true);
    expect(estIdPersonne("../x")).toBe(false);
  });
});
