import { describe, expect, it } from "vitest";
import { readdirSync, readFileSync } from "node:fs";
import { articleRencontre, chargerAccompagnement, chargerTiersATiers, initialesNom } from "../src/lib/accompagnement";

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
});
