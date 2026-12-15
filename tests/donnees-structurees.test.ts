import { describe, expect, it } from "vitest";
import { adressePostale, enJsonLd, organisation } from "../src/lib/donnees-structurees";

describe("données structurées", () => {
  it("décrit l'organisation sans champ à compléter", () => {
    const o = organisation({ email: "hello@troistiers.space", adresse: "32 rue Léopold, 5500 Dinant", linkedin: "https://www.linkedin.com/company/1/", facebook: "a_completer" }, "https://troistiers.space");
    expect(o.url).toBe("https://troistiers.space/");
    expect(o.address).toEqual({ "@type": "PostalAddress", streetAddress: "32 rue Léopold", postalCode: "5500", addressLocality: "Dinant", addressCountry: "BE" });
    expect(o.sameAs).toEqual(["https://www.linkedin.com/company/1/"]);
  });
  it("ignore une adresse illisible et échappe les chevrons", () => {
    expect(adressePostale("quelque part")).toBeNull();
    expect(enJsonLd({ a: "</script>" })).not.toContain("</script>");
  });
});
