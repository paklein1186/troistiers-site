import { describe, expect, it } from "vitest";
import { gunzipSync } from "node:zlib";
import { accepteGzip, compresser } from "../src/lib/compression";

const page = (type = "text/html; charset=utf-8", status = 200) => new Response("<p>" + "bonjour ".repeat(500) + "</p>", { status, headers: { "content-type": type } });
const req = (ae: string | null, method = "GET") => new Request("http://x/", { method, headers: ae ? { "accept-encoding": ae } : {} });

describe("compression des pages", () => {
  it("lit Accept-Encoding", () => {
    expect(accepteGzip("gzip, deflate, br")).toBe(true);
    expect(accepteGzip("br")).toBe(false);
    expect(accepteGzip("gzip;q=0, br")).toBe(false);
    expect(accepteGzip(null)).toBe(false);
  });
  it("compresse une page HTML quand le navigateur l'accepte", async () => {
    const r = compresser(req("gzip, br"), page());
    expect(r.headers.get("content-encoding")).toBe("gzip");
    expect(r.headers.get("vary")).toContain("Accept-Encoding");
    const brut = Buffer.from(await r.arrayBuffer());
    expect(brut.length).toBeLessThan(500);
    expect(gunzipSync(brut).toString()).toContain("bonjour bonjour");
  });
  it("laisse le reste tel quel", () => {
    expect(compresser(req(null), page()).headers.get("content-encoding")).toBeNull();
    expect(compresser(req("gzip"), page("image/webp")).headers.get("content-encoding")).toBeNull();
    expect(compresser(req("gzip"), page(undefined, 404)).headers.get("content-encoding")).toBeNull();
    expect(compresser(req("gzip", "HEAD"), page()).headers.get("content-encoding")).toBeNull();
  });
});
