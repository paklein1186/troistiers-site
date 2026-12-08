import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("../src/lib/base", () => ({ reperesProjet: vi.fn() }));
vi.mock("../src/lib/space2", async (orig) => ({ ...(await orig<typeof import("../src/lib/space2")>()), space2Configure: vi.fn(() => true), chargerLieux: vi.fn() }));

import { reperesProjet } from "../src/lib/base";
import { chargerLieux } from "../src/lib/space2";
import { besoinsDesLieux, sourceBesoinLieu } from "../src/lib/besoins-lieux";

afterEach(() => vi.clearAllMocks());

describe("besoins des lieux reliés (option A du 8/12)", () => {
  it("ne garde que les lieux Space2 reliés au projet, avec des besoins", async () => {
    vi.mocked(reperesProjet).mockResolvedValue({ territoires: [], lieux: [
      { cible: "space2_lieu", id: "L1", nom: "La Briktrie" }, { cible: "space2_lieu", id: "L3", nom: "Sans besoin" },
      { cible: "ctg_guild", id: "G1", nom: "Guilde" },
    ] });
    vi.mocked(chargerLieux).mockResolvedValue({ exemple: false, lieux: [
      { space2_id: "L1", tiers_lieu: "La Briktrie", besoins_mis_en_avant: ["Bénévoles", " "] },
      { space2_id: "L2", tiers_lieu: "Autre", besoins_mis_en_avant: ["Local"] },
      { space2_id: "L3", tiers_lieu: "Sans besoin", besoins_mis_en_avant: [] },
    ] });
    expect(await besoinsDesLieux("p")).toEqual([{ id: "L1", nom: "La Briktrie", besoins: ["Bénévoles"] }]);
  });

  it("aucun lieu relié : Space2 n'est pas lu", async () => {
    vi.mocked(reperesProjet).mockResolvedValue({ territoires: [], lieux: [] });
    expect(await besoinsDesLieux("p")).toEqual([]);
    expect(chargerLieux).not.toHaveBeenCalled();
  });

  it("données d'exemple (Space2 absent) : rien", async () => {
    vi.mocked(reperesProjet).mockResolvedValue({ territoires: [], lieux: [{ cible: "space2_lieu", id: "L1", nom: "x" }] });
    vi.mocked(chargerLieux).mockResolvedValue({ exemple: true, lieux: [{ space2_id: "L1", tiers_lieu: "x", besoins_mis_en_avant: ["a"] }] });
    expect(await besoinsDesLieux("p")).toEqual([]);
  });

  it("la source reste lisible", () => expect(sourceBesoinLieu("La Briktrie")).toContain("La Briktrie"));
});
