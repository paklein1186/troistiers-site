import { readFileSync } from "node:fs";
import { beforeEach, describe, expect, it } from "vitest";
import {
  absolue, adresseOdoo, blocDate, dateUtc, dernierePage, heuresLisibles, htmlSur, lireEvenementsOdoo, lireFicheOdoo, listeOdoo,
  ficheOdoo, periodeLisible, villeDe, viderMemoireOdoo,
} from "../src/lib/odoo";
import { estPagePublique } from "../src/lib/ia";

// Pages réelles d'Odoo (www.troistiers.space, 4 décembre 2026), téléphone et e-mails remplacés.
const lire = (n: string) => readFileSync(`tests/fixtures/odoo/${n}.html`, "utf8");
const B = "https://www.troistiers.space";

describe("listes d'événements d'Odoo", () => {
  it("lit les événements à venir : titre, date UTC, lieu, couverture, étiquettes", () => {
    const l = lireEvenementsOdoo(lire("liste-a-venir"), B);
    expect(l).toHaveLength(4);
    expect(l[0]).toMatchObject({
      slug: "bilan-et-cap-2027-le-rendez-vous-de-fin-d-annee-de-trois-tiers-36",
      titre: "Bilan et cap 2027 : le rendez-vous de fin d'année de Trois-Tiers",
      debut: "2026-12-07T11:00:00Z",
      resume: "Le rendez-vous de fin d'année du réseau",
      ville: "En ligne", enLigne: true,
      image: `${B}/web/image/11034-redirect/ecovillage-economie-solidaire.jpg`,
      etiquettes: ["Tiers à tiers", "Trois-Tiers"],
      inscription: `${B}/event/bilan-et-cap-2027-le-rendez-vous-de-fin-d-annee-de-trois-tiers-36/register`,
    });
    expect(l[1].titre).toBe("Les pièges d'une vision \"trop\" forte");
    expect(l.map((e) => e.debut)).toEqual([...l.map((e) => e.debut)].sort());
  });

  it("lit les événements passés et la pagination", () => {
    const p1 = lire("liste-passes-1");
    expect(dernierePage(p1)).toBe(3);
    const l = lireEvenementsOdoo(p1, B);
    expect(l).toHaveLength(12);
    const ag = l.find((e) => e.slug === "ag-extraordinaire-38")!;
    expect(ag).toMatchObject({ titre: "AG extraordinaire", debut: "2026-11-16T13:00:00Z", ville: "Dinant", enLigne: false, etiquettes: ["AG"] });
    expect(ag.image).toMatch(/^https:\/\/www\.troistiers\.space\/web\/image\/11040-/);
    // Couverture par défaut d'Odoo (guillemets différents) : adresse absolue aussi.
    const p3 = lireEvenementsOdoo(lire("liste-passes-3"), B);
    expect(p3).toHaveLength(5);
    expect(p3[0].image).toBe(`${B}/website_event/static/src/img/event_cover_4.jpg`);
    expect(p3.every((e) => e.image?.startsWith("https://"))).toBe(true);
  });

  it("ne reprend jamais le lien de visioconférence qu'Odoo glisse dans un bloc caché", () => {
    const l = lireEvenementsOdoo(lire("liste-passes-1"), B);
    const sfl = l.find((e) => e.slug === "spaces-for-life-seance-d-info-sur-le-voyage-d-etudes-en-france-erasmus-42")!;
    expect(sfl).toMatchObject({ ville: "En ligne", enLigne: true });
    expect(JSON.stringify(l)).not.toMatch(/zoom/i);
  });

  it("garde la compatibilité avec un balisage minimal", () => {
    const html = `
      <a class="x" href="/event/bilan-36/register" data-publish="on"><article itemscope="itemscope" itemtype="http://schema.org/Event">
        <meta itemprop="startDate" content="2026-12-07T11:00:00"/>
        <h5 itemprop="name">Bilan &amp; cap 2027 : l&#39;année</h5><div itemprop="description">Le rendez-vous</div></article></a>
      <a href="/event/dinant-40/register"><article itemscope="itemscope" itemtype="http://schema.org/Event">
        <meta itemprop="startDate" content="2026-12-03T17:00:00"/><span itemprop="name">Concilier</span>
        <small itemprop="location"><address><span itemprop="addressLocality">Dinant</span></address></small></article></a>`;
    const l = lireEvenementsOdoo(html, "https://odoo.ex");
    expect(l.map((e) => e.titre)).toEqual(["Concilier", "Bilan & cap 2027 : l'année"]);
    expect(l[1]).toMatchObject({ debut: "2026-12-07T11:00:00Z", resume: "Le rendez-vous", inscription: "https://odoo.ex/event/bilan-36/register", image: null });
    expect(l[0].ville).toBe("Dinant");
  });
});

describe("fiche d'un événement", () => {
  it("lit dates de début et de fin, description sûre, couverture (événement en ligne)", () => {
    const f = lireFicheOdoo(lire("fiche-en-ligne"), B, "bilan-et-cap-2027-le-rendez-vous-de-fin-d-annee-de-trois-tiers-36")!;
    expect(f).toMatchObject({ debut: "2026-12-07T11:00:00Z", fin: "2026-12-07T13:00:00Z", enLigne: true, adresse: "En ligne", inscriptionsCloses: false });
    expect(f.titre).toBe("Bilan et cap 2027 : le rendez-vous de fin d'année de Trois-Tiers");
    expect(f.image).toBe(`${B}/web/image/11034-redirect/ecovillage-economie-solidaire.jpg`);
    expect(f.description).toContain("<li><strong>Spaces for Life</strong>");
    expect(f.description).not.toMatch(/class=|style=|<section|<div/);
    expect(f.texte).toMatch(/^Bilan et cap 2027/);
    expect(f.texte).not.toContain(" ,");
  });

  it("lit l'adresse du lieu dans le lien d'agenda et les inscriptions closes", () => {
    const f = lireFicheOdoo(lire("fiche-sur-place"), B, "journee-collective-des-tiers-lieux-25")!;
    expect(f).toMatchObject({ debut: "2026-09-17T06:45:00Z", fin: "2026-09-17T14:00:00Z", enLigne: false, inscriptionsCloses: true });
    expect(f.adresse).toBe("Quatre Quarts, Rue Emile Henricot 61, Court-Saint-Etienne 1490");
    expect(villeDe(f.adresse!)).toBe("Court-Saint-Etienne");
    expect(f.description).toContain("<blockquote>");
    expect(f.description).not.toContain("<font");
  });

  it("ne lit rien sur une page qui n'est pas un événement", () => {
    expect(lireFicheOdoo("<html><body>Introuvable</body></html>", B, "x-1")).toBeNull();
  });
});

describe("HTML sûr", () => {
  it("retire scripts, styles, attributs et liens dangereux", () => {
    const h = htmlSur(`<p onclick="x()" style="color:red">Bonjour <script>alert(1)</script><a href="javascript:alert(1)">lien</a>
      <a href="/event" target="_blank">ici</a><iframe src="https://mal.ex"></iframe><img src="https://ailleurs.ex/a.png" onerror="x()">
      <img src="/web/image/1/a.png" alt="Une photo"></p><h1>Titre</h1><style>p{}</style><font color="red">rouge</font>`, B);
    expect(h).not.toMatch(/script|onclick|style|javascript|iframe|ailleurs|onerror|font|target/i);
    expect(h).toContain(`<a href="${B}/event" rel="noopener noreferrer">ici</a>`);
    expect(h).toContain(`<img src="${B}/web/image/1/a.png" alt="Une photo" loading="lazy" decoding="async">`);
    expect(h).toContain("<h3>Titre</h3>");
    expect(h).toContain("lien");
    expect(h).toContain("rouge");
  });
  it("retire les liens de visioconférence des descriptions", () => {
    const h = htmlSur(`<p>Rejoindre : https://zoom.us/j/123?pwd=abc <a href="https://meet.google.com/abc-def">la salle</a></p>`, B);
    expect(h).not.toMatch(/zoom|meet\.google|pwd/);
    expect(h).toContain("la salle");
  });
  it("une fiche dont le « lieu » est un lien de visioconférence est en ligne", () => {
    const html = lire("fiche-sur-place").replace(/location=Quatre[^"&]*/g, "location=https%3A%2F%2Fzoom.us%2Fj%2F00000000000");
    const f = lireFicheOdoo(html, B, "x-1")!;
    expect(f).toMatchObject({ adresse: "En ligne", enLigne: true });
  });
  it("échappe le texte", () => {
    expect(htmlSur("<p>&lt;b&gt; &amp; \"</p>", B)).toBe("<p>&lt;b&gt; &amp; &quot;</p>");
  });
  it("adresses absolues, http(s) seulement", () => {
    expect(absolue("/web/image/1", B)).toBe(`${B}/web/image/1`);
    expect(absolue("javascript:alert(1)", B)).toBeNull();
    expect(absolue("data:image/png;base64,AA", B)).toBeNull();
  });
});

describe("dates", () => {
  it("lit les formats d'Odoo (UTC)", () => {
    expect(dateUtc("2026-12-07 11:00:00Z")).toBe("2026-12-07T11:00:00Z");
    expect(dateUtc("2026-12-07T11:00:00")).toBe("2026-12-07T11:00:00Z");
    expect(dateUtc("n'importe quoi")).toBeNull();
  });
  it("affiche l'heure de Bruxelles, la plage horaire et les événements de plusieurs jours", () => {
    expect(periodeLisible("2026-12-07T11:00:00Z", "2026-12-07T13:00:00Z")).toBe("lundi 7 décembre 2026 · 12 h → 14 h");
    expect(heuresLisibles("2026-09-17T06:45:00Z", "2026-09-17T14:00:00Z")).toBe("8 h 45 → 16 h");
    expect(blocDate("2027-06-03T08:00:00Z", "2027-06-05T15:00:00Z")).toEqual({ jour: "3", mois: "juin", jourFin: "5", moisFin: null });
    expect(blocDate("2026-12-07T11:00:00Z", "2026-12-07T13:00:00Z")).toMatchObject({ jour: "7", jourFin: null });
    expect(periodeLisible("2027-06-03T08:00:00Z", "2027-06-05T15:00:00Z")).toBe("du 3 juin (10 h) au 5 juin 2027 (17 h)");
  });
});

describe("lecture et mémoire", () => {
  const MAINTENANT = Date.parse("2026-12-04T12:00:00Z");
  const base = adresseOdoo();
  const pages: Record<string, string> = {
    [`${base}/event`]: lire("liste-a-venir").replaceAll(B, base),
    [`${base}/event?date=old`]: lire("liste-passes-1"),
    [`${base}/event/page/2?date=old`]: lire("liste-passes-1").replace(/ag-extraordinaire-38/g, "autre-99"),
    [`${base}/event/page/3?date=old`]: lire("liste-passes-3"),
    [`${base}/event/journee-collective-des-tiers-lieux-25/register`]: lire("fiche-sur-place"),
  };
  let appels: string[] = [];
  let enPanne = false;
  const f = (async (url: string) => {
    appels.push(url);
    if (enPanne) throw new Error("Odoo en panne");
    const h = pages[url];
    return new Response(h ?? "introuvable", { status: h ? 200 : 404 });
  }) as unknown as typeof fetch;
  beforeEach(() => { viderMemoireOdoo(); appels = []; enPanne = false; });

  it("lit toutes les pages des événements passés, du plus récent au plus ancien", async () => {
    const r = await listeOdoo("passes", { f, maintenant: MAINTENANT });
    expect(appels).toHaveLength(3);
    expect(r.indisponible).toBe(false);
    expect(r.evenements).toHaveLength(18); // 12 + 1 nouveau en page 2 (doublons écartés) + 5
    expect(r.evenements[0].debut >= r.evenements.at(-1)!.debut).toBe(true);
    expect(r.evenements.some((e) => e.slug === "autre-99")).toBe(true);
  });

  it("garde la liste en mémoire puis sert la dernière copie quand Odoo ne répond plus", async () => {
    const a = await listeOdoo("a-venir", { f, maintenant: MAINTENANT });
    expect(a.evenements).toHaveLength(4);
    await listeOdoo("a-venir", { f, maintenant: MAINTENANT + 60_000 });
    expect(appels).toHaveLength(1); // mémoire de 30 minutes
    enPanne = true;
    const b = await listeOdoo("a-venir", { f, maintenant: Date.now() + 3600_000 }); // copie servie tout de suite
    expect(b.evenements.length).toBeGreaterThan(0);
    await new Promise((ok) => setTimeout(ok, 5));
    const c = await listeOdoo("a-venir", { f, maintenant: MAINTENANT });
    expect(c).toMatchObject({ ancienne: true, indisponible: false });
  });

  it("signale Odoo indisponible sans copie, sans attendre plus que prévu", async () => {
    enPanne = true;
    const r = await listeOdoo("a-venir", { f, maintenant: MAINTENANT });
    expect(r).toMatchObject({ evenements: [], indisponible: true });
    const lent = (() => new Promise(() => {})) as unknown as typeof fetch;
    viderMemoireOdoo();
    const t = Date.now();
    const r2 = await listeOdoo("passes", { f: lent, maintenant: MAINTENANT, attente: 50 });
    expect(Date.now() - t).toBeLessThan(1000);
    expect(r2.indisponible).toBe(true);
  });

  it("lit une fiche et complète la liste (heure de fin)", async () => {
    await listeOdoo("passes", { f, maintenant: MAINTENANT });
    const fiche = await ficheOdoo("journee-collective-des-tiers-lieux-25", { f, maintenant: MAINTENANT });
    expect(fiche?.fin).toBe("2026-09-17T14:00:00Z");
    const r = await listeOdoo("passes", { f, maintenant: MAINTENANT });
    expect(r.evenements.find((e) => e.slug === "journee-collective-des-tiers-lieux-25")?.fin).toBe("2026-09-17T14:00:00Z");
    expect(await ficheOdoo("../etc/passwd", { f })).toBeNull();
  });
});

describe("pages publiques pour les IA", () => {
  it("les fiches d'événements ont une version Markdown", () => {
    expect(estPagePublique("/agenda/ag-extraordinaire-38")).toBe(true);
    expect(estPagePublique("/agenda")).toBe(true);
  });
});
