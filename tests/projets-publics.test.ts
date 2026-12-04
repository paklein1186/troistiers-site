import { describe, expect, it } from "vitest";
import { avancementEtape, ficheDeProjet, ficheDeQuete, filtrer, lireFiltres } from "../src/lib/projets-publics";
import type { ProjetVu } from "../src/lib/base";

const projet = (x: Partial<ProjetVu>): ProjetVu => ({
  id: "p", niveau: 0, nature: "mission", titre: "T", phrase: null, theme: null, territoire: null, etape: "deploiement",
  sensibilite: "transparent", etape_verrouillee: false, elements: [], documents: [], ...x,
});
const classe = (code: string, ordre: number) => ({ code, libelle: code, ordre });

describe("liste unique des projets publics", () => {
  const fiches = [
    ficheDeProjet(projet({ id: "a", titre: "Accompagnement · Spa", classe: classe("mission", 1), territoire: "Liège", etape: "negociation" }), { connecte: false }),
    ficheDeProjet(projet({ id: "b", titre: "Réseau européen", classe: classe("groupe_travail", 3), territoire: "Namur", resume: "Coopération Erasmus" }), { connecte: false }),
    ficheDeProjet(projet({ id: "c", titre: "Finances", classe: classe("socle", 4) }), { connecte: false }),
    ficheDeProjet(projet({ id: "d", titre: "Admin", famille: { code: "x", famille: "socle", libelle: "Admin", ordre: 1 } }), { connecte: false }),
    ficheDeQuete({ id: "q", title: "1,000 sites", description: "Europe", quest_nature: null, status: "IDEA", cover_image_url: null, website_url: null, web_tags: [], url: "https://ctg/q", updated_at: null }),
  ].filter((f) => f !== null);

  it("écarte le socle, par classe ou par famille", () => {
    expect(fiches.map((f) => f.id)).toEqual(["a", "b", "q"]);
  });
  it("range une quête de la guilde d'après sa nature, sans la distinguer", () => {
    const q = ficheDeQuete({ id: "m", title: "M", description: null, quest_nature: "MISSION", status: "OPEN", cover_image_url: null, website_url: null, web_tags: [], url: "https://ctg/m", updated_at: null });
    expect([q.type, q.typeLibelle, q.pied]).toEqual(["mission", "Missions en cours", undefined]);
  });
  it("affiche les projets structurants, puis les groupes de travail, puis les missions", () => {
    const s = ficheDeProjet(projet({ id: "s", classe: classe("structurant", 2) }), { connecte: false })!;
    const v = filtrer([...fiches, s], lireFiltres(new URLSearchParams("")));
    expect(v.sections.map((g) => g.code)).toEqual(["structurant", "groupe_travail", "mission", "autre"]);
  });
  it("donne à tous les mêmes repères", () => {
    expect(avancementEtape("clos")).toBe("realise");
    expect(avancementEtape("en_pause")).toBe("en_cours");
    expect(fiches.find((f) => f.id === "q")!.avancement).toBe("idee");
    expect(fiches.find((f) => f.id === "a")!.lien).toBe("/projets/a");
  });
  it("filtre et compte (chaque compteur ignore son propre filtre)", () => {
    const v = filtrer(fiches, lireFiltres(new URLSearchParams("avancement=idee")));
    expect(v.resultat.map((f) => f.id)).toEqual(["a", "q"]);
    expect(v.types.map((t) => `${t.code}:${t.n}`)).toEqual(["groupe_travail:0", "mission:1", "autre:1"]);
    expect(v.sections.map((g) => g.code)).toEqual(["mission", "autre"]);
    expect(v.avancements.find((a) => a.code === "en_cours")!.n).toBe(1);
  });
  it("cherche sans accents dans le titre, le texte et le territoire", () => {
    expect(filtrer(fiches, lireFiltres(new URLSearchParams("q=cooperation"))).resultat.map((f) => f.id)).toEqual(["b"]);
    expect(filtrer(fiches, lireFiltres(new URLSearchParams("q=liege"))).resultat.map((f) => f.id)).toEqual(["a"]);
  });
});
