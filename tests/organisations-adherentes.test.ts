import { afterEach, describe, expect, it, vi } from "vitest";
import { adresseSure, ficheOrganisation, organisationsAdherentes, versFiche, versOrganisations, viderCacheOrganisations } from "../src/lib/organisations-adherentes";

const G = "4964c699-4684-43a9-b508-cee21c77e24e";
const C = "00000000-0000-0000-0000-0000000000c1";
const U = "00000000-0000-0000-0000-000000000001";

afterEach(() => { viderCacheOrganisations(); vi.unstubAllEnvs(); });

describe("organisations adhérentes", () => {
  it("lignes : entrées invalides écartées, adresses non web refusées", () => {
    const o = versOrganisations([
      { entity_type: "COMPANY", entity_id: C, nom: " Atelier ", logo_url: "javascript:alert(1)", description: "Ce qu'on fait",
        categorie: { nom: "Organisations", couleur: "#3a5a8c" }, membres: 2 },
      { entity_type: "USER", entity_id: C, nom: "x" },
      { entity_type: "GUILD", entity_id: "pas-un-uuid", nom: "y" },
    ]);
    expect(o).toEqual([{ id: C, ctg: "COMPANY", nom: "Atelier", logo: null, resume: "Ce qu'on fait", categorie: "Organisations", couleur: "#3a5a8c", membres: 2 }]);
    expect(versOrganisations({})).toBeNull();
    expect(adresseSure("https://x.org/l.png")).toBe("https://x.org/l.png");
    expect(adresseSure("data:image/png;base64,AAA")).toBeNull();
  });

  it("fiche : personnes visibles nommées, les autres comptées", () => {
    const f = versFiche({ entity_type: "COMPANY", entity_id: C, nom: "Atelier", logo_url: "https://x/l.png", description: "Long\n\nTexte",
      mission: "Mission", site_web: "https://atelier.be", linkedin: "ftp://non", categorie: null,
      membres: [{ user_id: U, nom: "Alice", avatar_url: null, accroche: "Coordinatrice" }, { user_id: "x", nom: "Pirate" }], autres_membres: 3 });
    expect(f?.visibles).toEqual([{ id: U, nom: "Alice", photo: null, accroche: "Coordinatrice" }]);
    expect(f?.autres).toBe(3);
    expect(f?.membres).toBe(4);
    expect(f?.liens).toEqual({ site: "https://atelier.be/" });
    expect(f?.resume).toBe("Mission");
    expect(versFiche(null)).toBeNull();
  });

  it("lecture : clé publique et guilde envoyées ; sans clé, inconnu (null)", async () => {
    expect(await organisationsAdherentes()).toBeNull();
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    vi.stubEnv("CTG_GUILD_ID", G);
    vi.stubEnv("CTG_ISSUER", "https://anzeimppqytonfxrnqxp.supabase.co/auth/v1");
    const f = vi.fn(async () => new Response(JSON.stringify([{ entity_type: "GUILD", entity_id: C, nom: "Collectif", membres: 1 }]), { status: 200 }));
    const o = await organisationsAdherentes(f as unknown as typeof fetch);
    expect(o?.[0].nom).toBe("Collectif");
    const [url, init] = f.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toMatch(/\/rest\/v1\/rpc\/guild_member_organisations$/);
    expect(JSON.parse(String(init.body))).toEqual({ p_guild_id: G });
    expect(await ficheOrganisation("pas-un-uuid", f as unknown as typeof fetch)).toBeNull();
  });
});
