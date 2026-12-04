import { describe, expect, it } from "vitest";
import { avecCompteurs, sectionActive, sectionsMembre, sousActif } from "../src/lib/navigation-membre";

const tout = { lieu: true, bibliotheque: true, projets: true, outils: true, coordination: true };

describe("barre latérale de l'espace membre", () => {
  it("ne montre que les sections ouvertes", () => {
    const ids = sectionsMembre({ lieu: false, bibliotheque: false, projets: true, outils: false, coordination: false }).map((s) => s.id);
    expect(ids).toEqual(["accueil", "projets", "compte"]);
    expect(sectionsMembre(tout).map((s) => s.id)).toContain("coordination");
  });

  it("allume la bonne section", () => {
    const s = sectionsMembre(tout);
    expect(sectionActive(s, "/membre", null)).toBe("accueil");
    expect(sectionActive(s, "/membre", "codes")).toBe("compte");
    expect(sectionActive(s, "/membre", "lieu")).toBe("lieu");
    expect(sectionActive(s, "/membre/projets/abc", null)).toBe("projets");
    expect(sectionActive(s, "/membre/projets/brouillons", null)).toBe("coordination");
    expect(sectionActive(s, "/membre/quetes/salle-attente", null)).toBe("coordination");
    expect(sectionActive(s, "/membre/bibliotheque/packs/", null)).toBe("bibliotheque");
    expect(sectionActive(s, "/membre/entretien/12", null)).toBe("lieu");
  });

  it("sans coordination, les pages d'équipe n'allument rien", () => {
    const s = sectionsMembre({ ...tout, coordination: false });
    expect(sectionActive(s, "/membre/quetes/liaison", null)).toBeNull();
    expect(sectionActive(s, "/membre/projets/brouillons", null)).toBe("projets");
  });

  it("allume la sous-page", () => {
    const s = sectionsMembre(tout);
    const biblio = s.find((x) => x.id === "bibliotheque");
    expect(sousActif(biblio, "/membre/bibliotheque")).toBe("/membre/bibliotheque");
    expect(sousActif(biblio, "/membre/bibliotheque/packs/retour")).toBe("/membre/bibliotheque/packs");
    expect(sousActif(biblio, "/membre/bibliotheque/1234")).toBe("/membre/bibliotheque");
    const projets = s.find((x) => x.id === "projets");
    expect(sousActif(projets, "/membre/projets/abc/pilote")).toBe("/membre/projets");
  });
});

describe("compteurs de la coordination dans le menu", () => {
  const files = { "/membre/projets/brouillons": "brouillons", "/membre/quetes/liaison": "aClasser" };
  const sections = sectionsMembre({ lieu: false, bibliotheque: false, projets: true, outils: false, coordination: true });
  it("pose le nombre sur chaque file et le total sur la section", () => {
    const s = avecCompteurs(sections, { brouillons: 3, aClasser: 2 }, files);
    const coord = s.find((x) => x.id === "coordination")!;
    expect(coord.n).toBe(5);
    expect(coord.sous!.find((l) => l.href === "/membre/projets/brouillons")!.n).toBe(3);
    expect(coord.sous!.find((l) => l.href === "/membre/revue")!.n).toBeUndefined();
    expect(s.find((x) => x.id === "projets")!.n).toBeUndefined();
  });
  it("ne change rien quand les compteurs sont inconnus", () => {
    expect(avecCompteurs(sections, null, files)).toBe(sections);
  });
});
