import { describe, expect, it } from "vitest";
import { nettoyerCommunication, sansVisio, titreInterne, titrePublic } from "../src/lib/nettoyage-communication";
import type { Communication } from "../src/lib/base";

const com = (x: Partial<Communication>): Communication => ({
  ref: "cp-1", titre: "Titre", texte: null, resume: null, ligne: "evenement", statut: "published", diffusion: "public",
  publics: [], date_prevue: null, publie_le: null, quand: null, visuel_url: null, lien: null, liens: [], lieu: null, niveau_min: 0, ...x,
});

describe("liens et codes de visio", () => {
  it("retire la ligne du lien Zoom et les codes, garde le reste", () => {
    const t = "C'est aujourd'hui !\n\nInscription : https://www.troistiers.space/event/x\nLien Zoom : https://zoom.us/j/96872853773\nID de réunion : 968 7285 3773\nCode secret : 123456\n\nÀ tout à l'heure !";
    expect(sansVisio(t)).toBe("C'est aujourd'hui !\n\nInscription : https://www.troistiers.space/event/x\n\nÀ tout à l'heure !");
  });
  it("reconnaît Meet, Teams et les sous-domaines Zoom", () => {
    expect(sansVisio("a\nhttps://us02web.zoom.us/j/1\nb")).toBe("a\nb");
    expect(sansVisio("a\nRejoindre : meet.google.com/abc-defg-hij")).toBe("a");
    expect(sansVisio("https://teams.microsoft.com/l/meetup-join/x")).toBeNull();
  });
  it("ne touche pas un texte qui parle de zoom sans lien", () => {
    expect(sansVisio("On fait un zoom sur les lieux.")).toBe("On fait un zoom sur les lieux.");
  });
  it("retire les liens de visio des liens de la nouvelle", () => {
    const c = nettoyerCommunication(com({ lien: "https://zoom.us/j/1", liens: [{ url: "https://zoom.us/j/1", label: "Zoom" }, { url: "https://www.troistiers.space/event/x", label: "Inscription" }] }));
    expect(c.lien).toBeNull();
    expect(c.liens.map((l) => l.label)).toEqual(["Inscription"]);
  });
});

describe("titres internes", () => {
  it("repère les étiquettes de l'export du 11/12", () => {
    expect(titreInterne("Séminaire Argent et tiers-lieux · annonce du 11/12 (Facebook, LinkedIn, WhatsApp Annonces)")).toBe(true);
    expect(titreInterne("Bilan et cap 2027 · rappel J-2")).toBe(true);
    expect(titreInterne("Bilan et cap 2027 · rappel du jour J")).toBe(true);
    expect(titreInterne("Bilan et cap 2027 : vos questions pour le rendez-vous du 7 décembre")).toBe(false);
    expect(titreInterne("Trois-Tiers prend un nouveau cap · lundi 7 décembre, 12 h, en ligne")).toBe(false);
  });
  it("prend la première phrase du résumé", () => {
    expect(titrePublic("Bilan et cap 2027 · rappel J-2", "Lundi, 12 h, en ligne : Trois-Tiers présente son nouveau cap. Venez !"))
      .toBe("Lundi, 12 h, en ligne : Trois-Tiers présente son nouveau cap");
    expect(titrePublic("Séminaire Argent et tiers-lieux · annonce du 11/12 (Facebook, LinkedIn, WhatsApp Annonces)",
      "💶 Argent et tiers-lieux : de la relation individuelle aux outils communs"))
      .toBe("💶 Argent et tiers-lieux : de la relation individuelle aux outils communs");
  });
  it("une phrase trop courte prend la suivante", () => {
    expect(titrePublic("Bilan · rappel du jour J", "C'est aujourd'hui ! Bilan et cap 2027, en ligne. Inscription gratuite."))
      .toBe("C'est aujourd'hui ! Bilan et cap 2027, en ligne");
  });
  it("sans résumé, retire l'étiquette du titre", () => {
    expect(titrePublic("Séminaire Argent · annonce du 11/12 (Facebook, LinkedIn)", null)).toBe("Séminaire Argent");
  });
  it("coupe un long résumé sur un mot", () => {
    const t = titrePublic("X · rappel J-2", "mot ".repeat(60));
    expect(t.length).toBeLessThanOrEqual(111);
    expect(t.endsWith("mot…")).toBe(true);
  });
});
