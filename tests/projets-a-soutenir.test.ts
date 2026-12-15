import { describe, expect, it } from "vitest";
import { assembler } from "../src/lib/projets-a-soutenir";

const ligne = (o: Partial<Parameters<typeof assembler>[0][number]>) => ({
  id: "p1", titre: "Un titre", resume: null, type: "gt" as const, quete: null, besoins: [], ...o,
});

describe("À soutenir, projets", () => {
  it("avant la quête : besoins publics de la base, lien vers la fiche publique", () => {
    const [p] = assembler([ligne({ besoins: [{ titre: "Bénévoles", description: null, categorie: "VOLUNTEER" }] })], new Map());
    expect(p.type).toBe("Groupe de travail");
    expect(p.lien).toBe("/projets/p1");
    expect(p.besoins).toEqual([{ texte: "Bénévoles", source: "projet", lien: null, quete: null }]);
  });
  it("titre non public : pas de lien", () => {
    const [p] = assembler([ligne({ titre: null, besoins: [{ titre: "Salle", description: null, categorie: "PLACE" }] })], new Map());
    expect(p.lien).toBeNull();
  });
  it("devenu quête : besoins lus sur la quête, et projet sans besoin public retiré", () => {
    const quetes = new Map([["q1", [{ texte: "Fonds", source: "ctg" as const, lien: "https://x/quests/q1", quete: "Rénovation" }]]]);
    const r = assembler([ligne({ quete: "q1" }), ligne({ id: "p2", quete: "q2" }), ligne({ id: "p3" })], quetes);
    expect(r.map((p) => p.id)).toEqual(["p1"]);
    expect(r[0].besoins[0].texte).toBe("Fonds");
  });
});
