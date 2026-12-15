/**
 * Compression gzip des pages produites par le serveur (HTML, Markdown, JSON, XML, texte). Le serveur Node d'Astro ne
 * compresse pas, et l'hébergement de la version d'essai non plus (vérifié le 15/12/2026) : une page de 50 Ko en pèse
 * environ 12 une fois compressée. Les fichiers statiques (photos, CSS, scripts) ne passent pas par ici.
 */
const TYPES = /^(text\/(html|markdown|plain|xml|css)|application\/(json|xml|rss\+xml|javascript))/i;

export function accepteGzip(acceptEncoding: string | null): boolean {
  return (acceptEncoding ?? "").split(",").some((e) => {
    const [nom, ...params] = e.trim().toLowerCase().split(";");
    const q = params.map((p) => p.trim()).find((p) => p.startsWith("q="));
    return nom === "gzip" && !(q && Number(q.slice(2)) === 0);
  });
}

export function compresser(requete: Request, r: Response): Response {
  if (requete.method === "HEAD" || !r.body || r.status !== 200) return r;
  if (r.headers.has("content-encoding") || !TYPES.test(r.headers.get("content-type") ?? "")) return r;
  if (!accepteGzip(requete.headers.get("accept-encoding"))) return r;
  const entetes = new Headers(r.headers);
  entetes.delete("content-length");
  entetes.set("content-encoding", "gzip");
  entetes.append("vary", "Accept-Encoding");
  return new Response(r.body.pipeThrough(new CompressionStream("gzip")), { status: r.status, statusText: r.statusText, headers: entetes });
}
