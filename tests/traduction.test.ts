import { describe, expect, it } from "vitest";
import { extraireTextes, lienVersAnglais, traduireHtml } from "../src/lib/traduction";

const page = `<!doctype html><html lang="fr"><head><title>Accueil · Trois-Tiers</title><meta name="description" content="Le réseau des tiers-lieux"></head>
<body><main><h1>Des lieux qui font tenir les territoires</h1>
<p class="lead" data-astro-cid-x>Voir <a href="/carte" class="lien">la carte</a> des <strong>lieux</strong>.</p>
<img src="/a.jpg" alt="Un cercle de chaises"><a href="/membre">Espace membre</a><a href="/accompagner#etapes">Accompagner</a>
<p data-no-translate>Article en français</p><script>const x = "Ne pas traduire";</script>
<p>Pas encore traduit</p></main></body></html>`;

const dico = {
  "Accueil · Trois-Tiers": "Home · Trois-Tiers",
  "Le réseau des tiers-lieux": "The third places network",
  "Des lieux qui font tenir les territoires": "Places that hold territories together",
  "Voir <1>la carte</1> des <2>lieux</2>.": "See the <1>map</1> of <2>places</2> & more.",
  "Un cercle de chaises": "A circle of chairs",
  "Espace membre": "Members' area",
  "Accompagner": "Support",
  "Article en français": "SHOULD NOT APPEAR",
};
const publique = (c: string) => ["/", "/carte", "/accompagner"].includes(c);

describe("traduction des pages publiques", () => {
  it("extrait les blocs avec leurs repères, sans scripts ni zones exclues", () => {
    const t = extraireTextes(page);
    expect(t).toContain("Voir <1>la carte</1> des <2>lieux</2>.");
    expect(t).toContain("Un cercle de chaises");
    expect(t).toContain("Le réseau des tiers-lieux");
    expect(t).not.toContain("Article en français");
    expect(t.join(" ")).not.toContain("Ne pas traduire");
  });
  it("traduit en gardant les balises d'origine, réécrit les liens publics vers /en", () => {
    const html = traduireHtml(page, dico, (h) => lienVersAnglais(h, publique));
    expect(html).toContain('<html lang="en">');
    expect(html).toContain('See the <a href="/en/carte" class="lien">map</a> of <strong>places</strong> &amp; more.');
    expect(html).toContain('alt="A circle of chairs"');
    expect(html).toContain("<title>Home · Trois-Tiers</title>");
    expect(html).toContain('content="The third places network"');
    expect(html).toContain('<a href="/membre">Members\' area</a>');
    expect(html).toContain('<a href="/en/accompagner#etapes">Support</a>');
    expect(html).toContain("Article en français");
    expect(html).toContain("Pas encore traduit");
    expect(html).not.toContain("SHOULD NOT APPEAR");
  });
  it("garde le français si les repères de la traduction ne correspondent pas", () => {
    const html = traduireHtml(page, { "Voir <1>la carte</1> des <2>lieux</2>.": "See <3>bad</3>" }, (h) => h);
    expect(html).toContain("la carte</a> des <strong");
  });
  it("lienVersAnglais : seulement les pages publiques internes", () => {
    expect(lienVersAnglais("/", publique)).toBe("/en");
    expect(lienVersAnglais("/carte?x=1", publique)).toBe("/en/carte?x=1");
    expect(lienVersAnglais("/membre", publique)).toBe("/membre");
    expect(lienVersAnglais("https://exemple.org/carte", publique)).toBe("https://exemple.org/carte");
    expect(lienVersAnglais("/en/carte", publique)).toBe("/en/carte");
    expect(lienVersAnglais("/savoirs/233/fiche.pdf", () => true)).toBe("/savoirs/233/fiche.pdf");
  });
});

import { readFileSync as lireFichier } from "node:fs";
import { parse as lireYaml } from "yaml";
describe("dictionnaire anglais", () => {
  it("se lit sans erreur (une clé en double ferait tomber toute la version anglaise)", () => {
    expect(() => lireYaml(lireFichier("i18n/en.yaml", "utf8"))).not.toThrow();
  });
});

describe("nombres qui changent", () => {
  it("reprend les nombres dans l'ordre à la place de {n}, sans toucher aux repères", async () => {
    const { chercher } = await import("../src/lib/traduction");
    const dico = { "<1>{n}</1> membres de la communauté": "<1>{n}</1> community members", "{n} lieux, dont {n} localisés": "{n} places, {n} located" };
    expect(chercher(dico, "<1>64</1> membres de la communauté")).toBe("<1>64</1> community members");
    expect(chercher(dico, "12 lieux, dont 9 localisés")).toBe("12 places, 9 located");
    expect(chercher(dico, "Autre texte 3")).toBeUndefined();
  });
});
