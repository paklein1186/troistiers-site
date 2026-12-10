import { describe, expect, it } from "vitest";
import { resolve } from "node:path";
import { chargerCommunaute } from "../src/lib/config";
import { niveauAcces, type Utilisateur } from "../src/lib/acces";

const c = chargerCommunaute(resolve(process.cwd(), "communaute.yaml"));
const qui = (profil: string, badges: Utilisateur["badges"] = []): Utilisateur => ({ email: "x@y.z", profil, badges });

describe("membranes de Trois-Tiers", () => {
  it("le grand public voit la vitrine, le résumé des missions, et rien de l'espace membre", () => {
    expect(niveauAcces(c, null, "vitrine")).toBe("complet");
    expect(niveauAcces(c, null, "missions_en_cours")).toBe("resume");
    expect(niveauAcces(c, null, "commun")).toBe("aucun");
  });

  it("l'observateur ne voit que le résumé de la communauté apprenante", () => {
    expect(niveauAcces(c, qui("observateur"), "communaute_apprenante")).toBe("resume");
    expect(niveauAcces(c, qui("observateur"), "commun")).toBe("aucun");
  });

  it("un adhérent accède au commun mais pas aux dossiers de mission", () => {
    const u = qui("lieu", [{ id: "adherent" }]);
    expect(niveauAcces(c, u, "commun")).toBe("complet");
    expect(niveauAcces(c, u, "cle_projet")).toBe("aucun");
  });

  it("le badge actif n'ouvre que sa propre mission", () => {
    const u = qui("accompagnant_freelance", [{ id: "adherent" }, { id: "actif", portee: { type: "projet", id: "palace" } }]);
    expect(niveauAcces(c, u, "cle_projet", { portee: { type: "projet", id: "palace" } })).toBe("filtre");
    expect(niveauAcces(c, u, "cle_projet", { portee: { type: "projet", id: "autre" } })).toBe("aucun");
  });

  it("un badge expiré ne compte plus", () => {
    const u = qui("accompagnant_freelance", [{ id: "actif", portee: { type: "projet", id: "palace" }, expire_le: "2020-01-01" }]);
    expect(niveauAcces(c, u, "cle_projet", { portee: { type: "projet", id: "palace" } })).toBe("aucun");
  });

  it("un financeur n'a jamais accès à l'OA", () => {
    expect(niveauAcces(c, qui("adherent", [{ id: "adherent" }, { id: "administrateur" }, { id: "financeur" }]), "oa")).toBe("aucun");
    expect(niveauAcces(c, qui("adherent", [{ id: "adherent" }, { id: "administrateur" }]), "oa")).toBe("complet");
    // Badge Financeur expiré : le verrou tombe avec lui.
    expect(niveauAcces(c, qui("adherent", [{ id: "administrateur" }, { id: "financeur", expire_le: "2000-01-01T00:00:00Z" }]), "oa")).toBe("complet");
  });

  it("l'équipe voit toutes les missions en détail", () => {
    expect(niveauAcces(c, qui("equipe", [{ id: "equipe" }]), "cle_projet")).toBe("complet");
  });
});

import { versUtilisateur, type ProfilCtg } from "../src/lib/ctg";

describe("traduction du profil ChangeTheGame", () => {
  const base: ProfilCtg = { email: "a@b.c", name: "A", guild_member: false, is_guild_admin: false, membership: null, badges: [] };

  it("sans lien avec la guilde : grand public", () => {
    expect(versUtilisateur(base, c).profil).toBe("public");
  });

  it("membre de la guilde sans cotisation : observateur", () => {
    const u = versUtilisateur({ ...base, guild_member: true }, c);
    expect(u.profil).toBe("observateur");
    expect(niveauAcces(c, u, "commun")).toBe("aucun");
  });

  it("adhésion en cours, quelle que soit la formule : profil adherent, badge adhérent daté, accès au commun", () => {
    const u = versUtilisateur({ ...base, guild_member: true, membership: { active: true, plan_code: "lieu_moins_20", current_period_end: "2099-01-01T00:00:00Z" } }, c);
    expect(u.profil).toBe("adherent");
    expect(u.badges).toContainEqual({ id: "adherent", expire_le: "2099-01-01T00:00:00Z" });
    expect(niveauAcces(c, u, "commun")).toBe("complet");
  });

  it("profil tiré du badge Adhérent de CTG, sans regarder la formule", () => {
    expect(versUtilisateur({ ...base, guild_member: true, badges: [{ code: "adherent", expires_at: "2099-01-01T00:00:00Z", scope: null }] }, c).profil).toBe("adherent");
    expect(versUtilisateur({ ...base, guild_member: true, badges: [{ code: "adherent", expires_at: "2000-01-01T00:00:00Z", scope: null }] }, c).profil).toBe("observateur");
    expect(versUtilisateur({ ...base, guild_member: true, membership: { active: false, plan_code: "adhesion", current_period_end: null } }, c).profil).toBe("observateur");
  });

  it("badges de fonction Financeur et Administrateur repris de CTG", () => {
    const u = versUtilisateur({ ...base, guild_member: true, badges: [{ code: "financeur", expires_at: null, scope: null }, { code: "administrateur", expires_at: null, scope: null }] }, c);
    expect(u.badges.map((b) => b.id)).toEqual(["financeur", "administrateur"]);
    expect(u.profil).toBe("observateur");
  });

  it("carte accompagnant sans adhésion : compte comme adhérent (communaute.yaml, compte_comme)", () => {
    const u = versUtilisateur({ ...base, guild_member: true, badges: [{ code: "accompagnant", expires_at: "2099-01-01T00:00:00Z", scope: null }] }, c);
    expect(u.profil).toBe("adherent");
    expect(u.badges).toContainEqual({ id: "accompagnant", expire_le: "2099-01-01T00:00:00Z", portee: undefined });
    expect(u.badges).toContainEqual({ id: "adherent", expire_le: "2099-01-01T00:00:00Z", via: "accompagnant" });
    expect(niveauAcces(c, u, "commun")).toBe("complet");
    expect(niveauAcces(c, u, "outil_charte_accompagnants")).toBe("complet");
  });

  it("accompagnant et cotisation : un seul badge adhérent, celui de la cotisation", () => {
    const u = versUtilisateur({ ...base, membership: { active: true, plan_code: "accompagnant_freelance", current_period_end: "2099-06-01T00:00:00Z" },
      badges: [{ code: "accompagnant", expires_at: null, scope: null }] }, c);
    expect(u.badges.filter((b) => b.id === "adherent")).toEqual([{ id: "adherent", expire_le: "2099-06-01T00:00:00Z" }]);
  });

  it("badge accompagnant expiré : plus d'accès d'adhérent", () => {
    const u = versUtilisateur({ ...base, guild_member: true, badges: [{ code: "accompagnant", expires_at: "2000-01-01T00:00:00Z", scope: null }] }, c);
    expect(niveauAcces(c, u, "commun")).toBe("aucun");
  });

  it("badge actif sur une quête : ouvre ce seul projet", () => {
    const u = versUtilisateur({ ...base, membership: { active: true, plan_code: "accompagnant_freelance", current_period_end: null },
      badges: [{ code: "actif", expires_at: "2099-01-01T00:00:00Z", scope: { type: "quest", id: "q1" } }] }, c);
    expect(niveauAcces(c, u, "cle_projet", { portee: { type: "projet", id: "q1" } })).toBe("filtre");
    expect(niveauAcces(c, u, "cle_projet", { portee: { type: "projet", id: "q2" } })).toBe("aucun");
  });

  it("administrateur de la guilde : équipe", () => {
    const u = versUtilisateur({ ...base, is_guild_admin: true }, c);
    expect(u.profil).toBe("equipe");
    expect(niveauAcces(c, u, "equipe")).toBe("complet");
  });

  it("codes de badge inconnus du site : ignorés", () => {
    const u = versUtilisateur({ ...base, badges: [{ code: "inconnu", expires_at: null, scope: null }] }, c);
    expect(u.badges).toEqual([]);
  });
});

import { ceQueAdhesionOuvrirait } from "../src/lib/acces";
describe("ce que l'adhésion ouvrirait (6A)", () => {
  const c = chargerCommunaute();
  it("un·e observateur·rice voit ce qu'un·e adhérent·e a de plus", () => {
    const l = ceQueAdhesionOuvrirait(c, { email: "o@test", profil: "observateur", badges: [] });
    expect(l.length).toBeGreaterThan(0);
    expect(l.every((e) => e.groupe !== "public")).toBe(true);
    expect(l.some((e) => e.id === "bibliotheque")).toBe(true);
  });
  it("rien de plus pour un·e adhérent·e", () => {
    expect(ceQueAdhesionOuvrirait(c, { email: "a@test", profil: "adherent", badges: [{ id: "adherent" }] })).toEqual([]);
  });
});
