import { describe, expect, it } from "vitest";
import { accesEssaiAccorde } from "../src/lib/essai";

const basic = (u: string, p: string) => "Basic " + Buffer.from(`${u}:${p}`).toString("base64");

describe("version d'essai", () => {
  it("sans mot de passe réglé, tout est ouvert", () => expect(accesEssaiAccorde(null, "")).toBe(true));
  it("refuse sans en-tête ou avec un mauvais mot de passe", () => {
    expect(accesEssaiAccorde(null, "secret")).toBe(false);
    expect(accesEssaiAccorde(basic("equipe", "faux"), "secret")).toBe(false);
    expect(accesEssaiAccorde("Bearer x", "secret")).toBe(false);
  });
  it("accepte le bon mot de passe, quel que soit le nom", () => {
    expect(accesEssaiAccorde(basic("equipe", "secret"), "secret")).toBe(true);
    expect(accesEssaiAccorde(basic("", "a:b"), "a:b")).toBe(true);
  });
});
