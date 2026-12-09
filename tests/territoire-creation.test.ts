import { afterEach, describe, expect, it, vi } from "vitest";
import { creerTerritoireCtg, lireNouveauTerritoire } from "../src/lib/identites";

describe("création d'un territoire sur ChangeTheGame", () => {
  afterEach(() => vi.unstubAllEnvs());

  it("refuse un nom trop court ou un niveau inconnu", () => {
    expect(lireNouveauTerritoire({ nom: "A", niveau: "TOWN", granularite: "NUTS3" })).toBeNull();
    expect(lireNouveauTerritoire({ nom: "Dinant", niveau: "GLOBAL", granularite: "NUTS3" })).toBeNull();
    expect(lireNouveauTerritoire({ nom: "Dinant", niveau: "TOWN", granularite: "XXX" })).toBeNull();
  });

  it("garde les coordonnées seulement par paire valide", () => {
    expect(lireNouveauTerritoire({ nom: " Dinant ", niveau: "TOWN", granularite: "DISTRICT_OR_COMMUNE", latitude: 50.26, longitude: 4.91 }))
      .toEqual({ nom: "Dinant", niveau: "TOWN", granularite: "DISTRICT_OR_COMMUNE", description: null, latitude: 50.26, longitude: 4.91 });
    const t = lireNouveauTerritoire({ nom: "Dinant", niveau: "TOWN", granularite: "NUTS3", latitude: 50.26, longitude: 999 });
    expect([t?.latitude, t?.longitude]).toEqual([null, null]);
  });

  it("écrit au nom de la personne et renvoie la fiche", async () => {
    vi.stubEnv("CTG_ISSUER", "https://ctg.example/auth/v1");
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    const appels: { url: string; init: RequestInit }[] = [];
    const f = (async (url: string, init: RequestInit) => {
      appels.push({ url, init });
      return new Response(JSON.stringify([{ id: "11111111-2222-3333-4444-555555555555", name: "Dinant", level: "TOWN" }]), { status: 201 });
    }) as unknown as typeof fetch;
    const fiche = await creerTerritoireCtg("jeton-perso", { nom: "Dinant", niveau: "TOWN", granularite: "DISTRICT_OR_COMMUNE", description: null, latitude: null, longitude: null }, f);
    expect(fiche).toEqual({ cible: "ctg_territoire", id: "11111111-2222-3333-4444-555555555555", nom: "Dinant", niveau: "TOWN" });
    expect(appels[0].url).toContain("/rest/v1/territories");
    const h = appels[0].init.headers as Record<string, string>;
    expect(h.authorization).toBe("Bearer jeton-perso");
    expect(JSON.parse(String(appels[0].init.body))).not.toHaveProperty("created_by_user_id");
  });
});
