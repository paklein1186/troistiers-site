import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { chargerVisuels, visuelDe } from "../src/lib/visuels";

describe("visuels d'en-tête", () => {
  it("chaque fichier déclaré existe dans public/visuels", () => {
    for (const [page, v] of Object.entries(chargerVisuels())) {
      expect(existsSync(`public/visuels/${v.fichier}`), page).toBe(true);
    }
  });
  it("trouve la page, avec ou sans / final, et refuse un nom de fichier douteux", () => {
    expect(visuelDe("/communaute/")?.url).toBe("/visuels/communaute.webp"); // version allégée (scripts/optimiser-visuels.mjs)
    expect(visuelDe("/membre")).toBeNull();
    expect(visuelDe("/x", { "/x": { fichier: "../secret.jpg" } })).toBeNull();
    expect(visuelDe("/x", { "/x": { fichier: "a.jpg');x" } })).toBeNull();
  });
});
