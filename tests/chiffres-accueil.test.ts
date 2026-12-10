import { afterEach, describe, expect, it, vi } from "vitest";
import { avecNombre, compterMembresGuilde, totalDeContentRange } from "../src/lib/chiffres-accueil";

describe("chiffres de l'accueil (option 2A de l'audit)", () => {
  afterEach(() => vi.unstubAllEnvs());

  it("lit le total dans Content-Range", () => {
    expect(totalDeContentRange("0-0/42")).toBe(42);
    expect(totalDeContentRange("*/7")).toBe(7);
    expect(totalDeContentRange(null)).toBeNull();
    expect(totalDeContentRange("0-0/*")).toBeNull();
  });

  it("garde le texte écrit si le nombre manque ou vaut zéro", () => {
    const c = { fort: "Des dizaines de", texte: "membres", source: "membres_guilde" };
    expect(avecNombre(c, null).fort).toBe("Des dizaines de");
    expect(avecNombre(c, 0).fort).toBe("Des dizaines de");
    expect(avecNombre(c, 1234).fort).toBe((1234).toLocaleString("fr-BE"));
  });

  it("compte les membres de la guilde par une requête HEAD, sans lire les personnes", async () => {
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    vi.stubEnv("CTG_ISSUER", "https://exemple.supabase.co/auth/v1");
    vi.stubEnv("CTG_GUILD_ID", "4964c699-4684-43a9-b508-cee21c77e24e");
    const f = vi.fn(async (url: string, init: RequestInit) => {
      expect(url).toContain("/rest/v1/guild_members?guild_id=eq.4964c699");
      expect(init.method).toBe("HEAD");
      expect((init.headers as Record<string, string>).prefer).toBe("count=exact");
      return new Response(null, { status: 206, headers: { "content-range": "0-0/57" } });
    });
    expect(await compterMembresGuilde(f as unknown as typeof fetch)).toBe(57);
  });

  it("sans clé publique : aucun appel", async () => {
    vi.stubEnv("CTG_CLE_PUBLIQUE", "");
    const f = vi.fn();
    expect(await compterMembresGuilde(f as unknown as typeof fetch)).toBeNull();
    expect(f).not.toHaveBeenCalled();
  });
});
