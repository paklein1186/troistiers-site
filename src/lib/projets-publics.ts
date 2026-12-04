import type { ProjetVu } from "./base";
import type { QueteCtg } from "./quetes-ctg";

/**
 * Page publique /projets : une seule liste filtrable (demande de PA du 4/12 : « pourquoi toutes ces sections ? qui
 * homogénéise ? »). La base Trois-Tiers homogénéise : chaque projet de la base (missions, projets structurants, groupes
 * de travail, rangés par leur classe de quête de communaute.yaml) et chaque quête publique de la guilde pas encore reliée
 * à un projet deviennent la même fiche, avec les mêmes trois repères : type, avancement, territoire.
 * Le socle (administration, finances) n'est jamais montré.
 */
export type Avancement = "idee" | "en_cours" | "realise";
export const AVANCEMENTS: Record<Avancement, string> = { idee: "En préparation", en_cours: "En cours", realise: "Réalisé" };

export interface FicheProjet {
  id: string;
  titre: string;
  texte: string;
  /** Code du type : classe de quête de la base, « ctg » (quête pas encore classée), « autre ». */
  type: string;
  typeLibelle: string;
  ordreType: number;
  avancement: Avancement | null;
  territoire: string | null;
  lien?: string;
  pied?: string;
  lienPied?: string;
  /** Texte de recherche (minuscules, sans accents). */
  cherche: string;
}

const ETAPES_IDEE = new Set(["emergence", "prospection", "negociation"]);
const ETAPES_REALISE = new Set(["capitalisation", "capitalisation_confirmee", "clos"]);
export function avancementEtape(etape: string | null | undefined): Avancement | null {
  if (!etape || etape === "abandonne") return null;
  if (ETAPES_IDEE.has(etape)) return "idee";
  if (ETAPES_REALISE.has(etape)) return "realise";
  return "en_cours"; // mise en place, déploiement, fin de chantier, en pause
}
export function avancementQuete(statut: string | null | undefined): Avancement | null {
  if (!statut) return null;
  if (statut === "IDEA") return "idee";
  if (statut === "COMPLETED") return "realise";
  return "en_cours";
}

export const sansAccents = (t: string) => t.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
const extrait = (t: string | null | undefined, n = 260) => (t && t.length > n ? `${t.slice(0, n - 3).trimEnd()}…` : t ?? "");

export function ficheDeProjet(p: ProjetVu, o: { connecte: boolean; profil?: (id: string) => string | null | undefined }): FicheProjet | null {
  if (p.famille?.famille === "socle" || p.classe?.code === "socle") return null;
  const type = p.classe?.code ?? "autre";
  const texte = [p.resume, p.enjeux].filter(Boolean).join(" ");
  const f: FicheProjet = {
    id: p.id, titre: p.titre, texte,
    type, typeLibelle: p.classe?.libelle ?? "Autres projets", ordreType: p.classe?.ordre ?? 50,
    avancement: avancementEtape(p.etape), territoire: p.territoire?.trim() || null,
    lien: o.connecte ? `/membre/projets/${p.id}` : `/projets/${p.id}`,
    pied: p.lead?.id ? `Pilotage : ${p.lead.nom ?? "voir le profil"}` : undefined,
    lienPied: p.lead?.id ? o.profil?.(p.lead.id) ?? undefined : undefined,
    cherche: "",
  };
  f.cherche = sansAccents([f.titre, f.texte, f.territoire, p.famille?.libelle].filter(Boolean).join(" "));
  return f;
}

export function ficheDeQuete(q: QueteCtg): FicheProjet {
  const reservee = q.access === "teaser";
  const f: FicheProjet = {
    id: q.id, titre: q.title, texte: extrait(q.description),
    type: "ctg", typeLibelle: "Quêtes proposées sur ChangeTheGame", ordreType: 60,
    avancement: avancementQuete(q.status), territoire: null,
    lien: reservee ? undefined : q.url,
    pied: reservee ? "Demander à rejoindre" : "Voir la quête",
    lienPied: reservee ? q.request_access_url ?? q.url : q.url,
    cherche: "",
  };
  f.cherche = sansAccents([f.titre, f.texte, ...(q.web_tags ?? [])].join(" "));
  return f;
}

export interface Filtres { type: string; avancement: string; territoire: string; q: string }

export function lireFiltres(p: URLSearchParams): Filtres {
  const v = (k: string) => (p.get(k) ?? "").trim().slice(0, 80);
  return { type: v("type"), avancement: v("avancement"), territoire: v("territoire"), q: v("q") };
}

/** Applique les filtres ; chaque compteur d'option tient compte des autres filtres (pas du sien). */
export function filtrer(fiches: FicheProjet[], f: Filtres) {
  const mots = sansAccents(f.q).split(/\s+/).filter(Boolean);
  const garde = (x: FicheProjet, sauf?: keyof Filtres) =>
    (sauf === "type" || !f.type || x.type === f.type)
    && (sauf === "avancement" || !f.avancement || x.avancement === f.avancement)
    && (sauf === "territoire" || !f.territoire || x.territoire === f.territoire)
    && mots.every((m) => x.cherche.includes(m));
  const compter = (sauf: keyof Filtres, cle: (x: FicheProjet) => string | null) => {
    const m = new Map<string, number>();
    for (const x of fiches) { const k = cle(x); if (k && garde(x, sauf)) m.set(k, (m.get(k) ?? 0) + 1); }
    return m;
  };
  const types = new Map<string, { libelle: string; ordre: number }>();
  for (const x of fiches) types.set(x.type, { libelle: x.typeLibelle, ordre: x.ordreType });
  const resultat = fiches.filter((x) => garde(x))
    .sort((a, b) => a.ordreType - b.ordreType || a.titre.localeCompare(b.titre, "fr"));
  return {
    resultat,
    types: [...types].sort((a, b) => a[1].ordre - b[1].ordre).map(([code, t]) => ({ code, libelle: t.libelle, n: compter("type", (x) => x.type).get(code) ?? 0 })),
    avancements: (Object.keys(AVANCEMENTS) as Avancement[]).map((code) => ({ code, libelle: AVANCEMENTS[code], n: compter("avancement", (x) => x.avancement).get(code) ?? 0 })),
    territoires: [...compter("territoire", (x) => x.territoire)].sort((a, b) => a[0].localeCompare(b[0], "fr")).map(([code, n]) => ({ code, libelle: code, n })),
  };
}
