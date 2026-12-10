import { describe, expect, it } from "vitest";
import { encoreValable, lireClient, siegesCouverts, mots, rapprocher, type CotisationOdoo } from "../src/lib/reprise-odoo";
import { FORMULAIRES, demandeDeSegment } from "../src/lib/formulaires";

const ligne = (reference: string, client: string, prochaine_facture = "2027-06-01"): CotisationOdoo => ({
  reference, client, montant: 100, plan: "Annuel", statut: "En cours", debut: "2025-06-01", prochaine_facture, fin: null,
  repris_le: null, repris_message: null,
});
const liste = [ligne("S00010", "La Ferme Essai ASBL, Camille Dupont"), ligne("S00011", "Dominique Martin"), ligne("S00012", "Autre Lieu, Alex Petit")];

describe("reprise des cotisations Odoo", () => {
  it("lit « Structure, personne »", () => {
    expect(lireClient("La Ferme Essai ASBL, Camille Dupont")).toEqual({ structure: "La Ferme Essai ASBL", personne: "Camille Dupont" });
    expect(lireClient("Dominique Martin")).toEqual({ structure: null, personne: "Dominique Martin" });
  });
  it("ignore accents, casse et mots vides", () => {
    expect(mots("L'Écurie de la Vallée ASBL")).toEqual(["ecurie", "vallee"]);
  });
  it("retrouve une personne par son nom", () => {
    const r = rapprocher({ nom: "dominique MARTIN", champs: {} }, liste);
    expect(r[0].cotisation.reference).toBe("S00011");
    expect(r).toHaveLength(1);
  });
  it("retrouve une structure même si une autre personne la réclame", () => {
    const r = rapprocher({ nom: "Sam Nouveau", champs: { structure: "la ferme essai" } }, liste);
    expect(r.map((x) => x.cotisation.reference)).toEqual(["S00010"]);
    expect(r[0].raisons).toContain("même structure");
  });
  it("la référence l'emporte", () => {
    const r = rapprocher({ nom: "Inconnu", champs: { reference: "s00012" } }, liste);
    expect(r[0]).toMatchObject({ score: 1, cotisation: { reference: "S00012" } });
  });
  it("ne propose rien sans ressemblance", () => {
    expect(rapprocher({ nom: "Personne Ailleurs", champs: {} }, liste)).toEqual([]);
  });
  it("échéance passée", () => {
    expect(encoreValable(ligne("S1", "X", "2026-01-01"), new Date("2026-12-10"))).toBe(false);
    expect(encoreValable(ligne("S1", "X", "2027-01-01"), new Date("2026-12-10"))).toBe(true);
  });
  it("sièges : 100 € + 50 € par personne supplémentaire", () => {
    const m = (montant: number, plan = "Annuel") => siegesCouverts({ ...ligne("S", "X"), montant, plan });
    expect([m(60), m(100), m(120), m(150), m(200), m(5, "Mensuel")]).toEqual([1, 1, 1, 2, 3, 1]);
  });
  it("le formulaire est déclaré", () => {
    expect(demandeDeSegment("reprise")).toBe("reprise_odoo");
    expect(FORMULAIRES.reprise_odoo.champs.find((c) => c.id === "pour")?.requis).toBe(true);
  });
});
