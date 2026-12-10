import { describe, expect, it } from "vitest";
import { existsSync } from "node:fs";
import { cheminDeMd, estPagePublique, mdDe, pageEnMarkdown, pagesFixes, robots, sommaireLlms } from "../src/lib/ia";

describe("lisibilité par les IA (llms.txt, pages .md)", () => {
  it("seules les pages publiques ont une version Markdown", () => {
    for (const c of ["/", "/accompagner", "/accompagner/360", "/tiers-a-tiers/jachere", "/actualites/cp-20261126-52", "/projets/abc", "/lieux/namur-1", "/carte/"]) {
      expect(estPagePublique(c), c).toBe(true);
    }
    for (const c of ["/membre", "/membre/coordination", "/membre/coordination/messages", "/admin", "/connexion", "/auth/rappel", "/outils/charte",
      "/proposer/evenement", "/code", "/adherer/payer", "/space2/entretien", "/inconnue", "/lieux/../membre"]) {
      expect(estPagePublique(c), c).toBe(false);
    }
  });
  it("adresses .md", () => {
    expect(cheminDeMd("/index.md")).toBe("/");
    expect(cheminDeMd("/accompagner/360.md")).toBe("/accompagner/360");
    expect(cheminDeMd("/accompagner")).toBeNull();
    expect(mdDe("/")).toBe("/index.md");
  });
  it("chaque page fixe existe dans le site", () => {
    for (const p of pagesFixes()) {
      const f = p.chemin === "/" ? "index" : p.chemin.slice(1);
      expect(existsSync(`src/pages/${f}.astro`) || existsSync(`src/pages/${f}/index.astro`), p.chemin).toBe(true);
      expect(p.description, p.chemin).not.toBe("");
    }
  });
  it("convertit le contenu de la page, sans menus ni formulaires, avec des liens complets", () => {
    const html = `<html><head><title>Le 360° · Trois-Tiers</title><meta name="description" content="Les trois sphères"></head><body>
      <header><nav><a href="/membre">Espace membre</a></nav></header>
      <main><nav class="onglets"><a href="/x">Onglet</a></nav><h1>360°</h1><p>Texte <a href="/accompagner">ici</a> et <a href="/membre">là</a>.</p>
      <a class="cellule" href="/tiers-a-tiers/jachere"><h3>Jachère</h3><p>Résumé</p></a>
      <form method="post"><input name="email"><button>Envoyer</button></form>
      <script>alert(1)</script><img src="/x.png" alt="x"></main><footer>Pied</footer></body></html>`;
    const { titre, markdown } = pageEnMarkdown(html, "/accompagner/360");
    expect(titre).toBe("Le 360°");
    expect(markdown).toContain("> Les trois sphères");
    expect(markdown).toContain("Source : https://troistiers.space/accompagner/360");
    expect(markdown).toContain("[ici](https://troistiers.space/accompagner.md)");
    expect(markdown).toContain("[là](https://troistiers.space/membre)");
    expect(markdown).toContain("### Jachère\n\nRésumé\n\n→ https://troistiers.space/tiers-a-tiers/jachere.md");
    expect(markdown).toContain("Formulaire à remplir en ligne");
    for (const absent of ["Espace membre", "Onglet", "alert", "x.png", "Pied", "Envoyer"]) expect(markdown).not.toContain(absent);
  });
  it("sommaire llms.txt et robots.txt", () => {
    const s = sommaireLlms([{ titre: "Jachère", chemin: "/tiers-a-tiers/jachere", description: "Repos", groupe: "Articles Tiers à Tiers" }]);
    expect(s.startsWith("# Trois-Tiers\n\n> ")).toBe(true);
    expect(s).toContain("- [Parcours en 10 étapes](https://troistiers.space/accompagner/360.md)");
    expect(s).toContain("## Articles Tiers à Tiers\n\n- [Jachère](https://troistiers.space/tiers-a-tiers/jachere.md): Repos");
    expect(robots()).toContain("Disallow: /\n");
  });
});
