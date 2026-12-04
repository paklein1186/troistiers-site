import { describe, expect, it } from "vitest";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import {
  altPhoto, articleRencontre, chargerAccompagnement, chargerTiersATiers, initialesNom, lienProfilCtg, photoAccompagnant,
} from "../src/lib/accompagnement";
import { photoDe } from "../src/lib/equipe";

describe("contenus repris de l'ancien site", () => {
  it("accompagnement : sphères, portefeuille et accompagnant·es complets", () => {
    const a = chargerAccompagnement();
    expect(a.spheres.liste.map((s) => s.id)).toEqual(["sociosphere", "technosphere", "biosphere"]);
    expect(a.portefeuille.length).toBe(4);
    expect(a.accompagnants.length).toBeGreaterThanOrEqual(20);
    for (const p of a.accompagnants) expect(p.nom && (p.bio || p.role), p.nom).toBeTruthy();
    for (const p of a.accompagnants) expect(["reseau", "expert"]).toContain(p.groupe);
  });

  it("chaque rencontre marquée « article » a son texte, et l'inverse", () => {
    const t = chargerTiersATiers();
    const fichiers = readdirSync("data/tiers-a-tiers").map((f) => f.replace(/\.md$/, ""));
    const avecArticle = t.rencontres.filter((r) => r.article).map((r) => r.id);
    expect([...fichiers].sort()).toEqual([...avecArticle].sort());
    for (const id of avecArticle) expect(articleRencontre(id)).toContain("<p>");
    expect(new Set(t.rencontres.map((r) => r.id)).size).toBe(t.rencontres.length);
  });

  it("aucun lien ni code d'enregistrement vidéo n'est publié", () => {
    for (const f of readdirSync("data/tiers-a-tiers")) {
      const texte = readFileSync(`data/tiers-a-tiers/${f}`, "utf8");
      expect(texte).not.toMatch(/zoom\.us|mot de passe|code secret|passcode/i);
    }
  });

  it("article : HTML brut échappé, identifiant filtré", () => {
    expect(articleRencontre("../package")).toBeNull();
    expect(articleRencontre("inexistant")).toBeNull();
  });

  it("initiales", () => {
    expect(initialesNom("Adrien 'Monkey' Delval")).toBe("AD");
    expect(initialesNom("Émilie Marchandise")).toBe("EM");
  });

  it("photos : chaque photo déclarée existe dans public/accompagnants, et aucun fichier n'est orphelin", () => {
    const a = chargerAccompagnement();
    const declarees = a.accompagnants.filter((p) => p.photo).map((p) => p.photo!);
    expect(declarees.length).toBeGreaterThanOrEqual(15);
    for (const p of a.accompagnants.filter((x) => x.photo)) {
      expect(existsSync(`public/accompagnants/${p.photo}`), p.nom).toBe(true);
      expect(photoAccompagnant(p, ["public"])).toBe(`/accompagnants/${p.photo}`);
    }
    expect(readdirSync("public/accompagnants").sort()).toEqual([...new Set(declarees)].sort());
    expect(photoAccompagnant({ nom: "X", photo: "../secret.jpg" }, ["public"])).toBeNull();
    expect(photoAccompagnant({ nom: "X", photo: "absente.jpg" }, ["public"])).toBeNull();
  });

  it("texte alternatif de la photo", () => {
    expect(altPhoto({ nom: "Nadia Bodart" })).toBe("Portrait de Nadia Bodart");
    expect(altPhoto({ nom: "Aurélie Portois" })).toBe("Portrait d’Aurélie Portois");
    expect(altPhoto({ nom: "Éric" })).toBe("Portrait d’Éric");
    expect(altPhoto({ nom: "N", photo_alt: "Nadia en atelier" })).toBe("Nadia en atelier");
  });

  it("profil ChangeTheGame : lien seulement avec un identifiant valide, jamais d'e-mail dans le fichier", () => {
    const guilde = "https://changethegame.xyz/guilds/4964c699-4684-43a9-b508-cee21c77e24e";
    const id = "11111111-2222-3333-4444-555555555555";
    expect(lienProfilCtg({ nom: "X", ctg_profil: id }, guilde)).toBe(`https://changethegame.xyz/users/${id}`);
    expect(lienProfilCtg({ nom: "X" }, guilde)).toBeNull();
    expect(lienProfilCtg({ nom: "X", ctg_profil: "pas-un-uuid" }, guilde)).toBeNull();
    expect(lienProfilCtg({ nom: "X", ctg_profil: id }, undefined)).toBeNull();
    for (const p of chargerAccompagnement().accompagnants) {
      if (p.ctg_profil) expect(p.ctg_profil, p.nom).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);
    }
    expect(readFileSync("data/accompagnement.yaml", "utf8")).not.toMatch(/@[\w-]+\.[a-z]{2,}/i);
  });

  it("équipe : photos reprises de l'ancien site trouvées par le nom", () => {
    expect(photoDe({ prenom: "Pierre-Alexandre", nom: "Klein" }, ["public"])).toBe("/equipe/pierre-alexandre-klein.jpg");
    expect(photoDe({ prenom: "Eveline", nom: "Lambertz" }, ["public"])).toBe("/equipe/eveline-lambertz.jpg");
    expect(photoDe({ prenom: "Isabelle", nom: "Bierlaire" }, ["public"])).toBeNull();
  });
});
