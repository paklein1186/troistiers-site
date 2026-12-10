import { describe, expect, it } from "vitest";
import { extraitHtml } from "../src/lib/floute";

describe("extrait de 20 % (H9)", () => {
  const p = (n: number) => `<p>${"mot ".repeat(n).trim()}</p>`;
  it("garde des blocs entiers jusqu'à 20 %", () => {
    const html = [p(30), p(30), p(30), p(30), p(30), p(30)].join("\n");
    const r = extraitHtml(html);
    expect(r.coupe).toBe(true);
    expect(r.html.split("\n")).toHaveLength(1);
  });
  it("au moins un bloc, jamais un titre seul à la fin", () => {
    const html = [p(5), "<h2>Titre</h2>", p(200)].join("\n");
    const r = extraitHtml(html);
    expect(r.html).toBe(p(5));
  });
  it("tout l'article n'est jamais public", () => {
    expect(extraitHtml([p(5), p(5)].join("\n"))).toEqual({ html: p(5), coupe: true });
  });
  it("un seul bloc : rien à couper", () => {
    expect(extraitHtml(p(100))).toEqual({ html: p(100), coupe: false });
  });
});
