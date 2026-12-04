import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { describe, expect, it } from "vitest";
import {
  aplatirArbre, articleVise, correspondanceTiersATiers, enMarkdown, estLienReunion, lirePageArticle, nomFichierSur,
  preparerCorps, reecrireLien, reparerMarkdownColle, resumeDe,
} from "../scripts/lib/odoo-savoirs.mjs";
import {
  ancetres, chargerSavoirs, chercherSavoirs, descendants, enfants, lienSavoir, rendreSavoir, sections, visuelSavoir, voisins,
  type ArbreSavoirs,
} from "../src/lib/savoirs";
import { chargerTiersATiers } from "../src/lib/accompagnement";
import { estPagePublique } from "../src/lib/ia";
import { situer } from "../src/lib/navigation";

const convertir = (html: string, titre = "Titre", retraits: string[] = []) => {
  const { racine } = preparerCorps(html, titre, retraits);
  return enMarkdown(racine, { images: (s: string) => (s.startsWith("data:") ? null : `/savoirs/1/${s.includes("youtube") ? "video" : "image"}.webp`), liens: (h: string) => reecrireLien(h, (n: number) => (n === 7 ? "/savoirs/7" : null)) });
};

describe("import Odoo : fonctions pures", () => {
  it("aplatit l'arbre en profondeur, avec parent et ordre", () => {
    expect(aplatirArbre({ 1: [2, 3], 2: [4], 3: [], 4: [] }, 1)).toEqual([
      { id: 2, parent: null, ordre: 1 }, { id: 4, parent: 2, ordre: 1 }, { id: 3, parent: null, ordre: 2 },
    ]);
    expect(aplatirArbre({ 1: [2], 2: [1, 2] }, 1)).toEqual([{ id: 2, parent: null, ordre: 1 }]); // pas de boucle
  });

  it("reconnaît les liens internes et réécrit les liens", () => {
    expect(articleVise("/knowledge/article/97")).toBe(97);
    expect(articleVise("https://www.troistiers.space/odoo/knowledge/98")).toBe(98);
    expect(articleVise("https://trois-tiers.odoo.com/knowledge/article/46")).toBe(46);
    expect(articleVise("https://exemple.org/knowledge/article/46")).toBeNull();
    const cible = (n: number) => (n === 7 ? "/savoirs/7" : null);
    expect(reecrireLien("/knowledge/article/7", cible)).toBe("/savoirs/7");
    expect(reecrireLien("/knowledge/article/8", cible)).toBeNull();
    expect(reecrireLien("/typesdemembres", cible)).toBe("/adherer");
    expect(reecrireLien("https://www.troistiers.space/shop", cible)).toBeNull();
    expect(reecrireLien("https://zoom.us/rec/share/abc", cible)).toBeNull();
    expect(reecrireLien("https://exemple.org/x", cible)).toBe("https://exemple.org/x");
    expect(reecrireLien("javascript:alert(1)", cible)).toBeNull();
    expect(estLienReunion("https://us02web.zoom.us/j/123")).toBe(true);
    expect(estLienReunion("https://zoomlaine.be")).toBe(false);
  });

  it("noms de fichiers sûrs", () => {
    expect(nomFichierSur('Livret "Faire tiers-lieu, la fresque" .pdf')).toBe("livret-faire-tiers-lieu-la-fresque.pdf");
    expect(nomFichierSur("Présentation Journée 3.PDF")).toBe("presentation-journee-3.pdf");
    expect(nomFichierSur("../../etc/passwd")).toBe("etc-passwd");
  });

  it("résumé : premier vrai paragraphe, sans titres, images ni phrases d'introduction répétées", () => {
    const md = "## Titre\n\n![](/x.webp)\n\nLes rendez-vous Tiers-à-Tiers sont des moments de partage ouverts à tous.\n\nUn **vrai** paragraphe avec [un lien](https://x.org) et assez long.";
    expect(resumeDe(md)).toBe("Un vrai paragraphe avec un lien et assez long.");
    expect(resumeDe(`Mot ${"long ".repeat(80)}`, 50).length).toBeLessThanOrEqual(51);
  });

  it("rapproche les titres des rencontres Tiers à Tiers déjà publiées", () => {
    const r = [
      { id: "enfants", titre: "La place des enfants dans nos collectifs et nos tiers-lieux", article: true },
      { id: "argent", titre: "Et si on parlait cash ?", article: false },
    ];
    expect(correspondanceTiersATiers("La place des enfants dans les tiers-lieux", r)?.id).toBe("enfants");
    expect(correspondanceTiersATiers("Et si on parlait cash !", r)).toBeNull(); // pas d'article sur le site : importé
    expect(correspondanceTiersATiers("Méthodes de votes pondérés", r)).toBeNull();
  });

  it("lit une page d'article Odoo", () => {
    const page = `<div class="o_knowledge_article_display_name"><span>🔎 Synthèse&nbsp;du diagnostic</span></div>
      <div class="o_knowledge_cover"><img src="/unsplash/abc/.jpg"></div><div class="o_knowledge_icon"> 🔎 </div>
      <div class="o_knowledge_article"><div class="o_readonly"><p>Corps</p></div></div>`;
    expect(lirePageArticle(page)).toEqual({ icone: "🔎", titre: "Synthèse du diagnostic", couverture: "/unsplash/abc/.jpg", corps: "<p>Corps</p>" });
  });

  it("convertit le corps : titre répété retiré, niveaux de titres, images, liens, index et sommaire Odoo retirés", () => {
    const md = convertir(`<h1>Titre</h1><h1>Partie</h1><h2><b>Sous-partie</b></h2><div data-embedded="tableOfContent"></div>
      <p>Voir <a href="/knowledge/article/7">l'article</a> et <a href="/knowledge/article/99">un autre</a>.</p>
      <h2><img src="https://www.troistiers.space/web/image/1/a.jpg"></h2><p><br></p>
      <div data-embedded="articleIndex" data-embedded-props="{}"></div>`);
    expect(md).toBe("## Partie\n\n### Sous-partie\n\nVoir [l'article](/savoirs/7) et un autre.\n\n![](/savoirs/1/image.webp)");
  });

  it("retire les enregistrements Zoom et leurs codes d'accès, garde le reste", () => {
    const retraits: string[] = [];
    const md = convertir(`<blockquote>🎥 <b>Vous pouvez regarder la vidéo complète</b> du rendez-vous.<br><a href="https://zoom.us/rec/share/xyz">https://zoom.us/rec/share/xyz</a><br>Mot de passe: 9Hk&amp;@n4L</blockquote>
      <p>Texte gardé. Code secret: !tI+nms1</p>`, "Titre", retraits);
    expect(md).toBe("Texte gardé.");
    expect(md).not.toMatch(/zoom|9Hk|tI\+n/);
    expect(retraits.join(" ")).toMatch(/zoom\.us/);
    expect(retraits).toContain("code d'accès");
  });

  it("vidéos et fichiers joints deviennent des liens ; tableaux sur une ligne par cellule", () => {
    const md = convertir(`<div data-embedded="video" data-embedded-props='{"videoId":"kcsbZq32uRY","platform":"youtube"}'></div>
      <span data-embedded="file" data-embedded-props='{"fileData":{"id":12,"access_token":"t","filename":"a.pdf","name":"Guide.pdf"}}'></span>
      <table><tr><th>A</th><th>B | C</th></tr><tr><td><ul><li>un</li><li>deux</li></ul></td><td><p>x</p></td></tr></table>`);
    expect(md).toContain("[![Voir la vidéo sur YouTube](/savoirs/1/video.webp)](https://www.youtube.com/watch?v=kcsbZq32uRY)");
    expect(md).toContain("📄 Guide.pdf"); // lien retiré par le résolveur de test (pas de copie), texte gardé
    expect(md).toContain("| A | B \\| C |\n| --- | --- |\n| • un<br>• deux | x |");
  });

  it("rend lisible le Markdown collé comme texte dans Odoo", () => {
    const colle = Array(10).fill("\\- \\*\\*Auteur\\*\\*, \\*Titre\\* \\[[site.org](http://site.org)\\]([https://site.org/a](https://site.org/a))").join("\n\n");
    const r = reparerMarkdownColle(`> \\## Sources\n\n${colle}`);
    expect(r).toContain("> ## Sources");
    expect(r).toContain("- **Auteur**, *Titre* [site.org](https://site.org/a)");
    expect(reparerMarkdownColle("un \\*\\* seul")).toBe("un \\*\\* seul");
  });
});

const ARBRE: ArbreSavoirs = {
  source: "", importe_le: "2026-12-04",
  articles: [
    { id: 1, titre: "Bibliothèque", ordre: 1 },
    { id: 2, titre: "Bibliographie", parent: 1, ordre: 1 },
    { id: 3, titre: "Reinventing Organisations", parent: 2, ordre: 1, resume: "Laloux et l'opale" },
    { id: 4, titre: "Gouvernance des communs", parent: 2, ordre: 2, couverture: "/savoirs/4/c.webp" },
    { id: 5, titre: "Tiers à Tiers", ordre: 2 },
    { id: 6, titre: "La jachère", parent: 5, ordre: 1, tiers_a_tiers: "jachere" },
  ],
};

describe("savoirs sur le site", () => {
  it("parcourt l'arbre", () => {
    expect(sections(ARBRE).map((s) => s.id)).toEqual([1, 5]);
    expect(enfants(ARBRE, 2).map((s) => s.id)).toEqual([3, 4]);
    expect(ancetres(ARBRE, 3).map((s) => s.id)).toEqual([1, 2]);
    expect(descendants(ARBRE, 1).map((s) => s.id)).toEqual([2, 3, 4]);
    expect(voisins(ARBRE, 3)).toEqual({ precedent: null, suivant: ARBRE.articles[3] });
    expect(lienSavoir(ARBRE.articles[5])).toBe("/tiers-a-tiers/jachere");
    expect(lienSavoir(ARBRE.articles[2])).toBe("/savoirs/3");
  });

  it("visuel d'une carte : couverture, sinon première image du texte ou d'un descendant", () => {
    const textes: Record<number, string> = { 3: "Texte\n\n![Couverture du livre](/savoirs/3/abc.webp)" };
    const lire = (id: number) => textes[id] ?? "";
    expect(visuelSavoir(ARBRE, 3, lire)).toBe("/savoirs/3/abc.webp");
    expect(visuelSavoir(ARBRE, 2, lire)).toBe("/savoirs/4/c.webp");
    expect(visuelSavoir(ARBRE, 5, lire)).toBeNull();
  });

  it("rend le Markdown : figures légendées, titres ancrés, tableaux qui défilent, HTML brut neutralisé", () => {
    const { html, sommaire } = rendreSavoir("## Idée centrale\n\n![Couverture](/savoirs/3/a.webp)\n\n| a | b |\n| --- | --- |\n| 1<br>2 | <script>x</script> |\n\n## Idée centrale\n\n![x](https://ailleurs.org/a.png) [lien](javascript:alert(1)) [doc](/savoirs/3/12-guide.pdf)");
    expect(html).toContain('<h2 id="idee-centrale">');
    expect(html).toContain('<h2 id="idee-centrale-2">');
    expect(sommaire.map((s) => s.id)).toEqual(["idee-centrale", "idee-centrale-2"]);
    expect(html).toContain('<figure><img src="/savoirs/3/a.webp" alt="Couverture" loading="lazy" decoding="async"><figcaption>Couverture</figcaption></figure>');
    expect(html).toContain('<div class="defile"><table>');
    expect(html).toContain("1<br>2");
    expect(html).not.toContain("<script>");
    expect(html).not.toContain("ailleurs.org");
    expect(html).not.toContain("javascript:");
    expect(html).toContain('<a href="/savoirs/3/12-guide.pdf" class="document" download>doc</a>');
  });

  it("cherche dans les titres et les textes, sans tenir compte des accents", () => {
    const lire = (id: number) => (id === 4 ? "Elinor Ostrom et la gouvernance des ressources naturelles." : "");
    expect(chercherSavoirs(ARBRE, "OSTROM", lire).map((t) => t.savoir.id)).toEqual([4]);
    expect(chercherSavoirs(ARBRE, "gouvernance", lire)[0].savoir.id).toBe(4);
    expect(chercherSavoirs(ARBRE, "jachere", lire).map((t) => t.savoir.id)).toEqual([6]);
    expect(chercherSavoirs(ARBRE, "  ", lire)).toEqual([]);
  });

  it("rubrique Apprendre et pages publiques pour les IA", () => {
    expect(situer("/savoirs")?.rubrique.id).toBe("apprendre");
    expect(situer("/savoirs/106")?.onglet).toBe("/savoirs");
    expect(estPagePublique("/savoirs")).toBe(true);
    expect(estPagePublique("/savoirs/106")).toBe(true);
  });
});

describe("données importées (data/savoirs)", () => {
  const arbre = chargerSavoirs();
  it("arbre cohérent : parents connus, fichiers présents, images et documents copiés", () => {
    expect(arbre.articles.length).toBeGreaterThan(100);
    const ids = new Set(arbre.articles.map((a) => a.id));
    expect(ids.size).toBe(arbre.articles.length);
    for (const a of arbre.articles) {
      if (a.parent !== undefined) expect(ids.has(a.parent)).toBe(true);
      if (!a.tiers_a_tiers && !a.a_venir) expect(existsSync(`data/savoirs/${a.id}.md`)).toBe(true);
      if (a.couverture) expect(existsSync(`public${a.couverture}`)).toBe(true);
    }
    for (const f of readdirSync("data/savoirs").filter((f) => f.endsWith(".md"))) {
      const texte = readFileSync(`data/savoirs/${f}`, "utf8");
      for (const m of texte.matchAll(/\]\((\/savoirs\/\d+\/[^)\s]+)\)/g)) expect(existsSync(`public${m[1]}`), `${f} → ${m[1]}`).toBe(true);
      for (const m of texte.matchAll(/\]\(\/savoirs\/(\d+)\)/g)) expect(ids.has(Number(m[1])), `${f} → /savoirs/${m[1]}`).toBe(true);
    }
  });

  it("rien de confidentiel ni de lien vers l'ancien site", () => {
    for (const f of readdirSync("data/savoirs").filter((f) => f.endsWith(".md"))) {
      const texte = readFileSync(`data/savoirs/${f}`, "utf8");
      expect(texte, f).not.toMatch(/zoom\.us|mot de passe|code secret|access_token|\/web\/content\/|troistiers\.space\/(knowledge|odoo|web)/i);
    }
  });

  it("les rencontres Tiers à Tiers ne sont pas dupliquées", () => {
    const tat = chargerTiersATiers().rencontres;
    for (const a of arbre.articles.filter((x) => x.tiers_a_tiers)) {
      expect(tat.find((r) => r.id === a.tiers_a_tiers)?.article).toBe(true);
      expect(existsSync(`data/savoirs/${a.id}.md`)).toBe(false);
    }
    for (const r of tat.filter((x) => x.savoir)) expect(arbre.articles.find((a) => a.id === r.savoir && !a.a_venir), r.id).toBeTruthy();
  });

  it("taille raisonnable des fichiers copiés", () => {
    let total = 0;
    for (const d of readdirSync("public/savoirs")) for (const f of readdirSync(`public/savoirs/${d}`)) {
      const t = statSync(`public/savoirs/${d}/${f}`).size;
      expect(t, `${d}/${f}`).toBeLessThanOrEqual(15 * 1024 ** 2);
      total += t;
    }
    expect(total).toBeLessThan(80 * 1024 ** 2);
  });
});
