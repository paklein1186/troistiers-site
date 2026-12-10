import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { autoriserEnvoi, estRobot, FORMULAIRES, typeDeSegment, verifier } from "../src/lib/formulaires";
import { lireEvenementsOdoo } from "../src/lib/odoo";

describe("formulaires de partage", () => {
  it("contact complet accepté, coordonnées nettoyées", () => {
    const v = verifier(FORMULAIRES.contact, { nom: " Alice ", email: "Alice@Ex.org", sujet: "Autre", demande: "Bonjour", inconnu: "x" });
    expect(v.ok).toBe(true);
    if (v.ok) {
      expect(v.saisie).toEqual({ nom: "Alice", email: "alice@ex.org", champs: { sujet: "Autre", demande: "Bonjour" } });
    }
  });
  it("champs requis, e-mail, lien et choix vérifiés", () => {
    const v = verifier(FORMULAIRES.ressource, { nom: "", email: "pas-un-mail", titre: "T", lien: "javascript:alert(1)", genre: "Piratage" });
    expect(v.ok).toBe(false);
    if (!v.ok) expect(Object.keys(v.erreurs).sort()).toEqual(["email", "genre", "lien", "nom"]);
  });
  it("événement : date au bon format", () => {
    const base = { nom: "A", email: "a@ex.org", titre: "T", lieu: "Namur", description: "D" };
    expect(verifier(FORMULAIRES.evenement, { ...base, date: "7 décembre" }).ok).toBe(false);
    expect(verifier(FORMULAIRES.evenement, { ...base, date: "2026-12-07" }).ok).toBe(true);
  });
  it("textes tronqués à leur longueur maximale", () => {
    const v = verifier(FORMULAIRES.tiers_a_tiers, { nom: "A", email: "a@ex.org", theme: "x".repeat(500), pourquoi: "p" });
    expect(v.ok && v.saisie.champs.theme.length).toBe(200);
  });
  it("piège à robots et plafond d'envois", () => {
    expect(estRobot({ site_web: "http://spam" })).toBe(true);
    expect(estRobot({ site_web: "" })).toBe(false);
    const t = 1_000_000;
    for (let i = 0; i < 5; i++) expect(autoriserEnvoi("1.2.3.4", t + i)).toBe(true);
    expect(autoriserEnvoi("1.2.3.4", t + 10)).toBe(false);
    expect(autoriserEnvoi("1.2.3.4", t + 16 * 60_000)).toBe(true);
  });
  it("adresses des pages", () => {
    expect(typeDeSegment("tiers-a-tiers")).toBe("tiers_a_tiers");
    expect(typeDeSegment("contact")).toBeNull();
  });
  it("les types correspondent à ceux de la base", () => {
    // La contrainte la plus récente sur messages_site.type (20261210170000_reprise_odoo.sql pour la reprise des cotisations Odoo).
    const sql = readFileSync("supabase/migrations/20261210170000_reprise_odoo.sql", "utf8");
    for (const t of Object.keys(FORMULAIRES)) expect(sql).toContain(`'${t}'`);
  });
});

describe("événements Odoo", () => {
  const html = `
    <a class="x" href="/event/bilan-36/register" data-publish="on"><article itemscope="itemscope" itemtype="http://schema.org/Event">
      <meta itemprop="startDate" content="2026-12-07T11:00:00"/>
      <h5 itemprop="name">Bilan &amp; cap 2027 : l&#39;année</h5><div itemprop="description">Le rendez-vous</div></article></a>
    <a href="/event/dinant-40/register"><article itemscope="itemscope" itemtype="http://schema.org/Event">
      <meta itemprop="startDate" content="2026-12-03T17:00:00"/><span itemprop="name">Concilier</span>
      <span itemprop="addressLocality">Dinant</span></article></a>`;
  it("lit titre, date (UTC), ville et lien d'inscription, triés par date", () => {
    const l = lireEvenementsOdoo(html, "https://odoo.ex");
    expect(l.map((e) => e.titre)).toEqual(["Concilier", "Bilan & cap 2027 : l'année"]);
    expect(l[1]).toMatchObject({ debut: "2026-12-07T11:00:00Z", resume: "Le rendez-vous", inscription: "https://odoo.ex/event/bilan-36/register" });
    expect(l[0].ville).toBe("Dinant");
  });
});
