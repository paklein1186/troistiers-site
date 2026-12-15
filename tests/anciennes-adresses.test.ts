import { describe, expect, it } from "vitest";
import { nouvelleAdresse } from "../src/lib/anciennes-adresses";

const u = (chemin: string) => new URL("https://troistiers.space" + chemin);

describe("anciennes adresses d'Odoo", () => {
  it("renvoie les pages vers celles qui ont pris la suite", () => {
    expect(nouvelleAdresse(u("/accompagnateur-ice-s"), "")).toBe("/accompagner/accompagnants");
    expect(nouvelleAdresse(u("/biosphere/"), "")).toBe("/accompagner/360#biosphere");
    expect(nouvelleAdresse(u("/shop/cotisation-tiers-lieu-en-activite-10"), "")).toBe("/adherer");
    expect(nouvelleAdresse(u("/customers/industry/agriculture-1"), "")).toBe("/carte");
    expect(nouvelleAdresse(u("/terms"), "")).toBe("/mentions-legales");
  });
  it("laisse passer les adresses du site", () => {
    for (const c of ["/", "/contact", "/tiers-a-tiers", "/agenda", "/shopping", "/membre"]) expect(nouvelleAdresse(u(c), "")).toBeNull();
  });
  it("envoie les événements vers Odoo s'il a un autre domaine, sinon vers l'agenda", () => {
    expect(nouvelleAdresse(u("/event/initiation-2?x=1"), "https://odoo.troistiers.space")).toBe("https://odoo.troistiers.space/event/initiation-2?x=1");
    expect(nouvelleAdresse(u("/event/initiation-2"), "https://troistiers.space")).toBe("/agenda");
    expect(nouvelleAdresse(u("/newslettersub"), "")).toBe("/agenda");
  });
});
