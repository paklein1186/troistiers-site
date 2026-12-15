import { describe, expect, it } from "vitest";
import { chargerCommunaute } from "../src/lib/config";
import { enqueteOuverte, essaiEntretien, essaiPourEntretien } from "../src/lib/entretien-essai";
import type { Utilisateur } from "../src/lib/acces";

// Enquêtes ouvertes sans adhésion (décision de PA du 15/12) : en entier, mais seulement pour une personne connectée.
const c = chargerCommunaute();
const SFL = "4ecececd-5684-4056-8963-cfe877601595";
const observateur: Utilisateur = { email: "test@exemple.org", profil: "observateur", badges: [] };

describe("enquêtes ouvertes sans adhésion", () => {
  it("la candidature Spaces for Life est ouverte", () => {
    expect(enqueteOuverte(c, SFL)?.titre).toMatch(/Spaces for Life/);
    expect(enqueteOuverte(c, "autre")).toBeNull();
    expect(enqueteOuverte(c, null)).toBeNull();
  });
  it("lève la limite d'essai pour cette enquête seulement", () => {
    expect(essaiEntretien(c, observateur)).not.toBeNull();
    expect(essaiPourEntretien(c, observateur, SFL)).toBeNull();
    expect(essaiPourEntretien(c, observateur, null)).toBe(essaiEntretien(c, observateur));
  });
});
