import { describe, expect, it } from "vitest";
import { besoinsCroises, memeBesoin } from "../src/lib/besoins-croises";

const ctg = (titre: string) => ({ titre, description: null, categorie: null, quete: "Rénover la grange", lien: "https://changethegame.xyz/quests/q1" });

describe("besoins des lieux, lecture croisée", () => {
  it("reconnaît un même besoin dit autrement", () => {
    expect(memeBesoin("Bénévoles pour la cantine du samedi", "Des bénévoles pour la cantine")).toBe(true);
    expect(memeBesoin("Matériel de menuiserie", "Un·e comptable")).toBe(false);
  });
  it("ChangeTheGame d'abord, puis l'entretien sans les doublons", () => {
    const l = besoinsCroises([ctg("Bénévoles pour la cantine")], ["Des bénévoles pour la cantine", "Matériel de menuiserie"]);
    expect(l.map((b) => [b.source, b.texte])).toEqual([["ctg", "Bénévoles pour la cantine"], ["space2", "Matériel de menuiserie"]]);
    expect(l[0].lien).toContain("/quests/q1");
  });
});
