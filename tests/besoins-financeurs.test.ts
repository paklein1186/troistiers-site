import { describe, expect, it, vi, beforeEach } from "vitest";
import { besoinsCtgParGuilde } from "../src/lib/besoins-financeurs";
import { chargerCommunaute } from "../src/lib/config";
import { niveauAcces } from "../src/lib/acces";

const G = "11111111-1111-1111-1111-111111111111";
describe("besoins des lieux pour les partenaires financiers", () => {
  beforeEach(() => {
    vi.stubEnv("CTG_CLE_PUBLIQUE", "cle-publique");
    vi.stubEnv("CTG_ISSUER", "https://exemple.supabase.co/auth/v1");
  });
  it("groupe les besoins ouverts des quêtes par guilde", async () => {
    const f = vi.fn(async (url: string) => {
      expect(url).toContain("status=eq.OPEN");
      expect(decodeURIComponent(url)).toContain(`quests.guild_id=in.(${G})`);
      return new Response(JSON.stringify([
        { title: "Un chauffe-eau", description: "", category: "MATERIAL", quest_id: "q1", quests: { title: "Rénover", guild_id: G } },
        { title: "Sans guilde", quest_id: "q2", quests: null },
      ]));
    });
    const m = await besoinsCtgParGuilde([G, "pas-un-uuid"], f as unknown as typeof fetch);
    expect(m.get(G)).toEqual([{ titre: "Un chauffe-eau", description: null, categorie: "MATERIAL", quete: "Rénover", lien: expect.stringContaining("/quests/q1") }]);
  });
  it("pages publiques : seulement les quêtes montrées sur les sites publics", async () => {
    const f = vi.fn(async (url: string) => {
      expect(decodeURIComponent(url)).toContain("quests.public_visibility=eq.public");
      return new Response("[]");
    });
    await besoinsCtgParGuilde([G], f as unknown as typeof fetch, true);
    expect(f).toHaveBeenCalledOnce();
  });
  it("sans clé publique, rien n'est lu", async () => {
    vi.stubEnv("CTG_CLE_PUBLIQUE", "");
    const f = vi.fn();
    expect((await besoinsCtgParGuilde([G], f as unknown as typeof fetch)).size).toBe(0);
    expect(f).not.toHaveBeenCalled();
  });
  it("la page s'ouvre au badge Partenaire financier, pas aux adhérents", () => {
    const c = chargerCommunaute();
    const u = (badges: string[]) => ({ id: "x", nom: "X", email: "x@ex.org", profil: "adherent", badges: badges.map((id) => ({ id })) }) as never;
    expect(niveauAcces(c, u(["adherent"]), "besoins_lieux")).toBe("aucun");
    expect(niveauAcces(c, u(["financeur"]), "besoins_lieux")).toBe("complet");
    expect(niveauAcces(c, null, "besoins_lieux")).toBe("aucun");
  });
});
