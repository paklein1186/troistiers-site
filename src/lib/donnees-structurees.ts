/**
 * Données structurées (schema.org, JSON-LD) de la page d'accueil : qui est Trois-Tiers, son adresse, ses réseaux.
 * Les moteurs de recherche s'en servent pour la fiche de l'organisation. Tout vient de data/contenu.yaml ; un champ
 * « à compléter » n'est jamais publié.
 */
export interface ContactOrganisation {
  email?: string; adresse?: string; numero_entreprise?: string;
  linkedin?: string; facebook?: string; instagram?: string; substack?: string;
}

const rempli = (v: unknown): v is string => typeof v === "string" && v.trim() !== "" && v !== "a_completer";

/** L'adresse « 32 rue Léopold, 5500 Dinant » en champs schema.org (null si elle ne se lit pas ainsi). */
export function adressePostale(adresse: string): Record<string, string> | null {
  const m = /^(.+?),\s*(\d{4})\s+(.+)$/.exec(adresse.trim());
  if (!m) return null;
  return { "@type": "PostalAddress", streetAddress: m[1], postalCode: m[2], addressLocality: m[3], addressCountry: "BE" };
}

export function organisation(contact: ContactOrganisation, site: string, autresLiens: string[] = [], description?: string) {
  const o: Record<string, unknown> = {
    "@context": "https://schema.org",
    "@type": "NGO",
    name: "Trois-Tiers",
    legalName: "Trois-Tiers asbl",
    url: `${site}/`,
    logo: `${site}/logo-trois-tiers.png`,
  };
  if (description) o.description = description;
  if (rempli(contact.email)) o.email = contact.email;
  const adr = rempli(contact.adresse) ? adressePostale(contact.adresse) : null;
  if (adr) o.address = adr;
  if (rempli(contact.numero_entreprise)) o.vatID = contact.numero_entreprise;
  const memes = [contact.linkedin, contact.facebook, contact.instagram, contact.substack, ...autresLiens].filter(rempli);
  if (memes.length) o.sameAs = memes;
  return o;
}

/** Le JSON à poser dans une balise <script type="application/ld+json"> (« < » échappé). */
export const enJsonLd = (o: unknown) => JSON.stringify(o).replace(/</g, "\\u003c");
