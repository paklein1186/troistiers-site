import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { parse } from "yaml";

// Les classes de quêtes de communaute.yaml (section quetes) et les données initiales de la migration de la base
// (20261204100000_permeabilite_a1_base.sql) disent la même chose : la base ne doit pas dériver du fichier.
const yaml = parse(readFileSync(new URL("../communaute.yaml", import.meta.url), "utf8")).quetes;
const sql = readFileSync(new URL("../supabase/migrations/20261204100000_permeabilite_a1_base.sql", import.meta.url), "utf8");
const bloc = (debut: string) => sql.slice(sql.indexOf(debut), sql.indexOf(";", sql.indexOf(debut)));
const tuples = (texte: string) => [...texte.matchAll(/\(([^()]*)\)/g)].slice(1)
  .map(([, t]) => t.split(",").map((v) => v.trim().replace(/^'|'$/g, "")));

describe("classes de quêtes", () => {
  it("les classes de la base sont celles de communaute.yaml", () => {
    const base = Object.fromEntries(tuples(bloc("INSERT INTO public.classes_quete")).map(([code, libelle, sensibilite, visibilite, longue, ordre]) =>
      [code, { libelle, sensibilite, visibilite_ctg: visibilite, quete_longue: longue === "true", ordre: Number(ordre) }]));
    const sansCtg = Object.fromEntries(Object.entries(yaml.classes as Record<string, Record<string, unknown>>)
      .map(([code, { ctg: _ctg, ...reste }]) => [code, reste]));
    expect(base).toEqual(sansCtg);
  });

  it("les codes ChangeTheGame de la base sont ceux de communaute.yaml", () => {
    const sql2 = readFileSync(new URL("../supabase/migrations/20261205100000_permeabilite_a2_envoi.sql", import.meta.url), "utf8");
    const base = Object.fromEntries([...sql2.matchAll(/WHEN '([a-z_]+)' THEN '([a-z_]+)'/g)].map(([, code, ctg]) => [code, ctg]));
    const attendu = Object.fromEntries(Object.entries(yaml.classes as Record<string, { ctg: string }>).map(([code, c]) => [code, c.ctg]));
    expect(base).toEqual(attendu);
  });

  it("les correspondances de la base sont celles de communaute.yaml", () => {
    const base: Record<string, Record<string, string>> = { familles: {}, chantiers: {}, natures: {} };
    for (const [type, ref, classe] of tuples(bloc("INSERT INTO public.classes_correspondances"))) {
      base[`${type}s`][ref] = classe === "NULL" ? "aucune" : classe;
    }
    expect(base).toEqual(yaml.correspondances);
  });

  it("chaque correspondance pointe vers une classe connue ou « aucune »", () => {
    for (const table of Object.values(yaml.correspondances) as Record<string, string>[]) {
      for (const classe of Object.values(table)) expect(["aucune", ...Object.keys(yaml.classes)]).toContain(classe);
    }
  });
});
