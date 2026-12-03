import { afterEach, describe, expect, it, vi } from "vitest";
import { lieuxAdherents, versLieux, viderCacheLieux } from "../src/lib/lieux-adherents";

const GUILDE = "4964c699-4684-43a9-b508-cee21c77e24e";
afterEach(() => { viderCacheLieux(); vi.unstubAllEnvs(); });

describe("lieux adhérents (CTG guild_member_places)", () => {
  it("garde les fiches de guilde valides, sans rien d'autre", () => {
    expect(versLieux([
      { entity_type: "GUILD", entity_id: "a", nom: " Le Palace ", territoire: { nom: "La Louvière" }, categorie: { couleur: "#3a7d44" } },
      { entity_type: "COMPANY", entity_id: "b", nom: "Asbl" },
      { entity_type: "GUILD", entity_id: "c", nom: "", territoire: null },
      { entity_type: "GUILD", entity_id: "d", nom: "Lieu", categorie: { couleur: "red;}" } },
    ])).toEqual([
      { id: "a", nom: "Le Palace", territoire: "La Louvière", couleur: "#3a7d44" },
      { id: "d", nom: "Lieu", territoire: null, couleur: null },
    ]);
    expect(versLieux({ erreur: 1 })).toBeNull();
  });
  it("inconnu sans clé, ou si CTG refuse (jamais « aucun lieu »)", async () => {
    vi.stubEnv("CTG_ISSUER", "https://x.supabase.co/auth/v1");
    vi.stubEnv("CTG_GUILD_ID", GUILDE);
    expect(await lieuxAdherents(vi.fn() as any)).toBeNull();
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    const refus = vi.fn(async () => new Response("{}", { status: 404 }));
    expect(await lieuxAdherents(refus as any)).toBeNull();
  });
  it("appelle la fonction publique de la guilde", async () => {
    vi.stubEnv("CTG_ISSUER", "https://x.supabase.co/auth/v1");
    vi.stubEnv("CTG_GUILD_ID", GUILDE);
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    const f = vi.fn(async () => new Response(JSON.stringify([{ entity_type: "GUILD", entity_id: "a", nom: "Lieu" }])));
    expect(await lieuxAdherents(f as any)).toEqual([{ id: "a", nom: "Lieu", territoire: null, couleur: null }]);
    const [url, init] = f.mock.calls[0] as any[];
    expect(url).toBe("https://x.supabase.co/rest/v1/rpc/guild_member_places");
    expect(JSON.parse(init.body)).toEqual({ p_guild_id: GUILDE });
  });
});
