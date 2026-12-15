/**
 * Entretien d'essai (demande de PA du 10/12/2026) : sans adhérer, une personne connectée (observateur·rice ou simple
 * compte ChangeTheGame) peut enregistrer son lieu et répondre aux premières questions de l'entretien. Pour continuer,
 * exprimer ses besoins ou répondre aux enquêtes, elle adhère.
 * Réglage dans communaute.yaml : espace nourrir_lieu, niveau « resume » = essai, nombre de réponses dans `essai`.
 * La limite est tenue par le site (Space2 ne la connaît pas).
 */
import type { Communaute } from "./config";
import type { Utilisateur } from "./acces";
import { niveauAcces } from "./acces";

export const ESSAI_PAR_DEFAUT = 5;

/** Nombre de réponses permises si la personne est à l'essai ; null si l'entretien lui est ouvert en entier. */
export function essaiEntretien(c: Communaute, u: Utilisateur | null): number | null {
  const n = niveauAcces(c, u, "nourrir_lieu");
  if (n === "aucun" || n === "complet" || n === "filtre") return null;
  return c.espaces.nourrir_lieu?.essai ?? ESSAI_PAR_DEFAUT;
}

/** Enquête ouverte sans adhésion (communaute.yaml › nourrir_lieu › enquetes_ouvertes) : son titre, ou null. */
export function enqueteOuverte(c: Communaute, code: string | null | undefined): { id: string; titre: string } | null {
  if (!code) return null;
  return c.espaces.nourrir_lieu?.enquetes_ouvertes?.find((x) => x.id === code) ?? null;
}

/** Limite d'un entretien précis : aucune pour une enquête ouverte, sinon celle de la personne. */
export const essaiPourEntretien = (c: Communaute, u: Utilisateur | null, campagne: string | null | undefined) =>
  enqueteOuverte(c, campagne) ? null : essaiEntretien(c, u);

/** Réponses déjà données par la personne dans un entretien. */
export const reponsesDonnees = (historique: { role: string }[]) => historique.filter((t) => t.role === "user").length;

/** L'essai est-il épuisé pour cet entretien ? */
export const essaiEpuise = (essai: number | null, historique: { role: string }[]) =>
  essai !== null && reponsesDonnees(historique) >= essai;
