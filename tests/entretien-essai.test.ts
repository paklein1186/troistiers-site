import { describe, expect, it } from "vitest";
import { chargerCommunaute } from "../src/lib/config";
import { essaiEntretien, essaiEpuise, reponsesDonnees } from "../src/lib/entretien-essai";

const c = chargerCommunaute();
const qui = (profil: string, badges: string[] = []) => ({ id: "u", email: "x@ex.org", nom: "X", profil, badges: badges.map((id) => ({ id })) }) as any;

describe("entretien d'essai sans adhésion (10/12)", () => {
  it("compte ChangeTheGame seul ou observateur : 5 réponses ; adhérent·e, équipe : entretien complet", () => {
    expect(essaiEntretien(c, qui("public"))).toBe(5);
    expect(essaiEntretien(c, qui("observateur"))).toBe(5);
    expect(essaiEntretien(c, qui("adherent", ["adherent"]))).toBeNull();
    expect(essaiEntretien(c, qui("equipe", ["equipe"]))).toBeNull();
  });
  it("compte les réponses de la personne, pas celles de l'assistant", () => {
    const h = [{ role: "assistant" }, { role: "user" }, { role: "assistant" }, { role: "user" }];
    expect(reponsesDonnees(h)).toBe(2);
    expect(essaiEpuise(2, h)).toBe(true);
    expect(essaiEpuise(5, h)).toBe(false);
    expect(essaiEpuise(null, h)).toBe(false);
  });
});
