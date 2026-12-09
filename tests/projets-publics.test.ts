import { describe, expect, it } from "vitest";
import { avancementEtape, enVitrine, ficheDeProjet, filtrer, lireFiltres } from "../src/lib/projets-publics";
import type { ProjetVu } from "../src/lib/base";

const projet = (x: Partial<ProjetVu>): ProjetVu => ({
  id: "p", niveau: 0, nature: "mission", titre: "T", phrase: null, theme: null, territoire: null, etape: "deploiement",
  sensibilite: "transparent", etape_verrouillee: false, elements: [], documents: [], ...x,
});
const ch = (type: string | null, statut = "qualifie") => ({ type, statut });
const quete = (id: string) => `https://ctg/quests/${id}`;

describe("vitrine des projets (9/12)", () => {
  const fiches = [
    ficheDeProjet(projet({ id: "a", titre: "Accompagnement · Spa", etat_chantier: ch("mission_accompagnants"), territoire: "Liège", etape: "negociation" }), { connecte: false, quete }),
    ficheDeProjet(projet({ id: "b", titre: "Réseau européen", etat_chantier: ch("gt"), territoire: "Namur", resume: "Coopération Erasmus", ctg_quete_id: "q1" }), { connecte: false, quete }),
    ficheDeProjet(projet({ id: "c", titre: "Finances", etat_chantier: ch("socle") }), { connecte: false }),
    ficheDeProjet(projet({ id: "d", titre: "Admin", etat_chantier: ch("gt"), famille: { code: "x", famille: "socle", libelle: "Admin", ordre: 1 } }), { connecte: false }),
    ficheDeProjet(projet({ id: "e", titre: "Champ pas encore trié", etat_chantier: ch("gt", "a_qualifier") }), { connecte: false }),
    ficheDeProjet(projet({ id: "f", titre: "Sans chantier" }), { connecte: false }),
    ficheDeProjet(projet({ id: "g", titre: "Piste close", etat_chantier: ch("piste", "clos"), etape: "clos" }), { connecte: false }),
  ].filter((f) => f !== null);

  it("ne montre que les projets validés par la coordination, jamais le socle", () => {
    expect(fiches.map((f) => f.id)).toEqual(["a", "b", "g"]);
    expect(enVitrine(projet({ etat_chantier: ch("gt", "en_sommeil") }))).toBe(true);
    expect(enVitrine(projet({ etat_chantier: ch("gt", "ecarte") }))).toBe(false);
  });
  it("range par type du handbook", () => {
    const v = filtrer(fiches, lireFiltres(new URLSearchParams("")));
    expect(v.sections.map((g) => g.titre)).toEqual(["Groupes de travail", "Missions avec accompagnant·es", "Pistes"]);
    const sansType = ficheDeProjet(projet({ id: "z", etat_chantier: ch(null) }), { connecte: false })!;
    expect(sansType.type).toBe("autre");
  });
  it("signale la quête ChangeTheGame d'un projet qui en est devenu une", () => {
    expect(fiches.find((f) => f.id === "b")!.quete).toBe("https://ctg/quests/q1");
    expect(fiches.find((f) => f.id === "a")!.quete).toBeUndefined();
  });
  it("donne à tous les mêmes repères", () => {
    expect(avancementEtape("clos")).toBe("realise");
    expect(avancementEtape("en_pause")).toBe("en_cours");
    expect(fiches.find((f) => f.id === "g")!.avancement).toBe("realise");
    expect(fiches.find((f) => f.id === "a")!.lien).toBe("/projets/a");
  });
  it("filtre et compte (chaque compteur ignore son propre filtre)", () => {
    const v = filtrer(fiches, lireFiltres(new URLSearchParams("avancement=idee")));
    expect(v.resultat.map((f) => f.id)).toEqual(["a"]);
    expect(v.types.map((t) => `${t.code}:${t.n}`)).toEqual(["gt:0", "mission_accompagnants:1", "piste:0"]);
    expect(v.avancements.find((a) => a.code === "en_cours")!.n).toBe(1);
  });
  it("cherche sans accents dans le titre, le texte et le territoire", () => {
    expect(filtrer(fiches, lireFiltres(new URLSearchParams("q=cooperation"))).resultat.map((f) => f.id)).toEqual(["b"]);
    expect(filtrer(fiches, lireFiltres(new URLSearchParams("q=liege"))).resultat.map((f) => f.id)).toEqual(["a"]);
  });
});
