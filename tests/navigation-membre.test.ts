import { describe, expect, it } from "vitest";
import { avecCompteurs, avecCompteursCoordination, estPageCoordination, sectionActive, sectionsCoordination, sectionsMembre, sousActif } from "../src/lib/navigation-membre";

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
    expect(sectionActive(s, "/membre/quetes/salle-attente", null)).toBeNull();
    expect(sectionActive(s, "/membre/bibliotheque/packs/", null)).toBe("bibliotheque");
    expect(sectionActive(s, "/membre/entretien/12", null)).toBe("lieu");
  });

  it("l'espace membre n'a qu'un lien de passage vers la coordination", () => {
    const coord = sectionsMembre(tout).find((x) => x.id === "coordination")!;
    expect(coord.passage).toBe(true);
    expect(coord.sous).toBeUndefined();
    expect(sectionsMembre({ ...tout, coordination: false }).some((x) => x.id === "coordination")).toBe(false);
  });

  it("l'équipe sans badge Coordination garde revue, brouillons et Pilote sous Projets", () => {
    const s = sectionsMembre({ ...tout, coordination: false, equipe: true });
    const projets = s.find((x) => x.id === "projets")!;
    expect(projets.sous!.map((l) => l.href)).toEqual(expect.arrayContaining(["/membre/revue", "/membre/projets/brouillons", "/membre/pilotes/pilote-33"]));
    expect(sectionActive(s, "/membre/pilotes/pilote-33", null)).toBe("projets");
    expect(sectionActive(s, "/membre/revue", null)).toBe("projets");
    expect(sectionActive(s, "/membre/quetes/liaison", null)).toBeNull();
    // La coordination ne les a pas dans l'espace membre : ils sont dans son espace.
    expect(sectionsMembre({ ...tout, equipe: true }).find((x) => x.id === "projets")!.sous!.some((l) => l.href === "/membre/revue")).toBe(false);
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

describe("espace coordination", () => {
  it("reconnaît ses pages", () => {
    expect(estPageCoordination("/membre/coordination")).toBe(true);
    expect(estPageCoordination("/membre/coordination/identites/")).toBe(true);
    expect(estPageCoordination("/membre/quetes/salle-attente")).toBe(true);
    expect(estPageCoordination("/membre/projets/brouillons")).toBe(true);
    expect(estPageCoordination("/membre/pilotes/pilote-33/retours")).toBe(false);   // le Pilote reste dans l'espace membre
    expect(estPageCoordination("/membre/projets/abc")).toBe(false);
    expect(estPageCoordination("/membre")).toBe(false);
    expect(estPageCoordination("/membre/coordinationx")).toBe(false);
  });
  it("allume la bonne file", () => {
    const s = sectionsCoordination();
    expect(s[0].passage).toBe(true);
    expect(sectionActive(s, "/membre/coordination", null)).toBe("tableau");
    expect(sectionActive(s, "/membre/coordination/messages", null)).toBe("messages");
    expect(sectionActive(s, "/membre/coordination/identites", null)).toBe("identites");
    expect(sectionActive(s, "/membre/coordination/champs", null)).toBe("champs");
    expect(s.map((x) => x.id)).toEqual(["membre", "tableau", "messages", "champs", "revue", "brouillons", "demandes", "a-valider", "identites"]);
    expect(s.every((x) => !x.aide)).toBe(true);
  });
  it("pose un nombre par file", () => {
    const s = avecCompteursCoordination(sectionsCoordination(), { brouillons: 3, champs: 1 },
      { "/membre/projets/brouillons": "brouillons", "/membre/coordination/champs": "champs" });
    expect(s.find((x) => x.id === "brouillons")!.n).toBe(3);
    expect(s.find((x) => x.id === "champs")!.n).toBe(1);
    expect(s.find((x) => x.id === "identites")!.n).toBeUndefined();
  });
});

describe("compteurs de la coordination dans le menu", () => {
  const files = { "/membre/projets/brouillons": "brouillons", "/membre/quetes/liaison": "aClasser" };
  const sections = sectionsMembre({ lieu: false, bibliotheque: false, projets: true, outils: false, coordination: true });
  it("pose le total sur le lien de passage", () => {
    const s = avecCompteurs(sections, { brouillons: 3, aClasser: 2 }, files);
    expect(s.find((x) => x.id === "coordination")!.n).toBe(5);
    expect(s.find((x) => x.id === "projets")!.n).toBeUndefined();
  });
  it("ne change rien quand les compteurs sont inconnus", () => {
    expect(avecCompteurs(sections, null, files)).toBe(sections);
  });
});
