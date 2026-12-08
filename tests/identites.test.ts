import { describe, expect, it } from "vitest";
import { candidatSur, candidatsEntite, candidatsPersonne, initiales, normaliser, scoreEntite, scorePersonne } from "../src/lib/identites";

const id = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, "0")}`;
const comptes = [
  { id: id(1), nom: "Pierre-Alexandre Klein" },
  { id: id(2), nom: "Yann Dupont" },
  { id: id(3), nom: "Yannick Vilain" },
  { id: id(4), nom: "Aurélie Portois" },
];

describe("rapprochement des personnes", () => {
  it("normalise accents et ponctuation", () => {
    expect(normaliser("  Aurélie-PORTOIS ! ")).toBe("aurelie portois");
    expect(initiales("Pierre-Alexandre Klein")).toBe("pak");
  });
  it("même nom complet : 1", () => {
    expect(scorePersonne("ap", "Aurélie Portois", "Aurelie Portois").score).toBe(1);
  });
  it("libellé « P-A » : initiales de Pierre-Alexandre", () => {
    const c = candidatsPersonne("pa", "P-A", comptes);
    expect(c[0].id).toBe(id(1));
  });
  it("prénom seul : « Yann » préfère Yann Dupont à Yannick", () => {
    const c = candidatsPersonne("yd", "Yann", comptes);
    expect(c[0].nom).toBe("Yann Dupont");
    expect(c[0].score).toBeGreaterThan(c[1]?.score ?? 0);
  });
  it("aucun candidat crédible : liste vide", () => {
    expect(candidatsPersonne("zz", "Zoé", comptes)).toEqual([]);
  });
  it("un candidat sûr seulement s'il devance nettement le suivant", () => {
    expect(candidatSur([{ score: 1 }])).toBe(true);
    expect(candidatSur([{ score: 0.9 }, { score: 0.85 }])).toBe(false);
  });
  it("ignore les identifiants qui ne sont pas des comptes CTG", () => {
    expect(candidatsPersonne("x", "Pierre-Alexandre Klein", [{ id: "pas-un-uuid", nom: "Pierre-Alexandre Klein" }])).toEqual([]);
  });
});

describe("rapprochement des lieux et organisations", () => {
  it("même nom, accents mis à part", () => {
    expect(scoreEntite("Ferme de la Vallée", "ferme de la vallee").score).toBe(1);
  });
  it("nom contenu dans l'autre", () => {
    const s = scoreEntite("La Louvière", "Ville de La Louvière");
    expect(s.score).toBeGreaterThanOrEqual(0.6);
  });
  it("mots vides ignorés", () => {
    expect(scoreEntite("Asbl de la Gare", "Les amis de la forêt").score).toBe(0);
  });
  it("classe les fiches de toutes les sources", () => {
    const c = candidatsEntite("GAL Pays de l'Ourthe", [
      { cible: "ctg_guild", id: "g1", nom: "GAL Pays de l'Ourthe" },
      { cible: "space2_lieu", id: "s1", nom: "Ourthe Vivante" },
      { cible: "ctg_company", id: "c1", nom: "Brasserie du Condroz" },
    ]);
    expect(c.map((x) => x.id)).toEqual(["g1", "s1"]);
  });
});

describe("lieux du Pilote : commune dans le champ « lieu », nom du lieu dans le titre", () => {
  const fiches = [
    { cible: "space2_lieu" as const, id: "s1", nom: "Le Phare", commune: "Andenne" },
    { cible: "space2_lieu" as const, id: "s2", nom: "Ferme du Phare", commune: "Namur" },
    { cible: "space2_lieu" as const, id: "s3", nom: "La Grange", commune: "Andenne" },
  ];
  it("retrouve le lieu par le titre de la mission et la commune", () => {
    const c = candidatsEntite("Andenne", fiches, ["Le Phare (Andenne)"]);
    expect(c[0].id).toBe("s1");
    expect(c[0].score).toBeGreaterThanOrEqual(0.9);
    expect(c.map((x) => x.id)).toContain("s3");   // même commune, moins probable
  });
  it("sans titre utile : seule la commune parle", () => {
    const c = candidatsEntite("Andenne", fiches, ["Mission d'accompagnement"]);
    expect(c.map((x) => x.id).sort()).toEqual(["s1", "s3"]);
  });
});
