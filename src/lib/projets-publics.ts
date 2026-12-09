import type { ProjetVu } from "./base";

/**
 * Page publique /projets, la vitrine (décision de PA du 9/12) : seuls les projets qualifiés par la coordination (qualifié,
 * en sommeil ou clos), rangés par type du handbook ; un champ encore dans la salle d'attente n'y figure pas, ni les quêtes
 * de la guilde non reliées (elles attendent dans la salle). Un projet devenu quête porte la pastille « Quête sur
 * ChangeTheGame ». Le socle (coordination, administration, finances) n'est jamais montré. Mêmes trois repères pour
 * chaque fiche : type, avancement, territoire.
 */
/** Types dans l'ordre d'affichage, avec leur intitulé de section. */
export const TYPES_AFFICHAGE: { code: string; titre: string }[] = [
  { code: "gt", titre: "Groupes de travail" },
  { code: "mission_accompagnants", titre: "Missions avec accompagnant·es" },
  { code: "mission_interne", titre: "Missions internes" },
  { code: "opportunite", titre: "Opportunités" },
  { code: "piste", titre: "Pistes" },
  { code: "autre", titre: "Autres projets" },
];
const ORDRE_TYPE = new Map(TYPES_AFFICHAGE.map((t, i) => [t.code, i + 1]));
const TITRE_TYPE = new Map(TYPES_AFFICHAGE.map((t) => [t.code, t.titre]));
/** Statuts de chantier qui ont passé la salle d'attente (validés par la coordination). */
const STATUTS_VITRINE = new Set(["qualifie", "en_sommeil", "clos"]);
/** Le projet a été validé par la coordination et n'est pas du socle : il peut figurer dans la vitrine. */
export function enVitrine(p: Pick<ProjetVu, "etat_chantier" | "famille" | "classe">): boolean {
  if (!p.etat_chantier || !STATUTS_VITRINE.has(p.etat_chantier.statut)) return false;
  return p.etat_chantier.type !== "socle" && p.famille?.famille !== "socle" && p.classe?.code !== "socle";
}
export type Avancement = "idee" | "en_cours" | "realise";
export const AVANCEMENTS: Record<Avancement, string> = { idee: "En préparation", en_cours: "En cours", realise: "Réalisé" };

export interface FicheProjet {
  /** Identifiant CTG de la personne du pied (carte au clic, 9/12). */
  personnePied?: string;
  id: string;
  titre: string;
  texte: string;
  /** Code du type du handbook (gt, mission_interne…), ou « autre ». */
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
  /** Adresse de la quête ChangeTheGame, si le projet en est devenu une. */
  quete?: string;
}

const ETAPES_IDEE = new Set(["emergence", "prospection", "negociation"]);
const ETAPES_REALISE = new Set(["capitalisation", "capitalisation_confirmee", "clos"]);
export function avancementEtape(etape: string | null | undefined): Avancement | null {
  if (!etape || etape === "abandonne") return null;
  if (ETAPES_IDEE.has(etape)) return "idee";
  if (ETAPES_REALISE.has(etape)) return "realise";
  return "en_cours"; // mise en place, déploiement, fin de chantier, en pause
}

export const sansAccents = (t: string) => t.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();

export function ficheDeProjet(p: ProjetVu, o: { connecte: boolean; profil?: (id: string) => string | null | undefined; quete?: (id: string) => string | null | undefined }): FicheProjet | null {
  if (!enVitrine(p)) return null;
  const type = p.etat_chantier?.type && ORDRE_TYPE.has(p.etat_chantier.type) ? p.etat_chantier.type : "autre";
  const texte = [p.resume, p.enjeux].filter(Boolean).join(" ");
  const f: FicheProjet = {
    id: p.id, titre: p.titre, texte,
    type, typeLibelle: TITRE_TYPE.get(type)!, ordreType: ORDRE_TYPE.get(type)!,
    avancement: avancementEtape(p.etape), territoire: p.territoire?.trim() || null,
    lien: o.connecte ? `/membre/projets/${p.id}` : `/projets/${p.id}`,
    pied: p.lead?.id ? `Pilotage : ${p.lead.nom ?? "voir le profil"}` : undefined,
    lienPied: p.lead?.id ? o.profil?.(p.lead.id) ?? undefined : undefined,
    personnePied: p.lead?.id ?? undefined,
    quete: p.ctg_quete_id ? o.quete?.(p.ctg_quete_id) ?? undefined : undefined,
    cherche: "",
  };
  f.cherche = sansAccents([f.titre, f.texte, f.territoire, p.famille?.libelle].filter(Boolean).join(" "));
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
  for (const t of TYPES_AFFICHAGE) if (fiches.some((x) => x.type === t.code)) types.set(t.code, { libelle: t.titre, ordre: ORDRE_TYPE.get(t.code)! });
  const resultat = fiches.filter((x) => garde(x))
    .sort((a, b) => a.ordreType - b.ordreType || a.titre.localeCompare(b.titre, "fr"));
  // Sections dans l'ordre d'affichage (seulement celles qui ont des projets après filtre).
  const sections = TYPES_AFFICHAGE.map((t) => ({ code: t.code, titre: t.titre, fiches: resultat.filter((x) => x.type === t.code) }))
    .filter((g) => g.fiches.length > 0);
  return {
    resultat,
    sections,
    types: [...types].sort((a, b) => a[1].ordre - b[1].ordre).map(([code, t]) => ({ code, libelle: t.libelle, n: compter("type", (x) => x.type).get(code) ?? 0 })),
    avancements: (Object.keys(AVANCEMENTS) as Avancement[]).map((code) => ({ code, libelle: AVANCEMENTS[code], n: compter("avancement", (x) => x.avancement).get(code) ?? 0 })),
    territoires: [...compter("territoire", (x) => x.territoire)].sort((a, b) => a[0].localeCompare(b[0], "fr")).map(([code, n]) => ({ code, libelle: code, n })),
  };
}
