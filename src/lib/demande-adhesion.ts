import { formulesDuProfil, QUANTITES, type Communaute, type DemandeQuantites } from "./config";
import type { DemandeCotisation } from "./ctg";

/**
 * Lit le formulaire « Adhérer » (paiement direct, adhésion simplifiée du 3/12) : formule, sièges offerts, renouvellement
 * automatique (seulement si la case est cochée, jamais par défaut) et code solidaire. Le montant n'est jamais lu ici :
 * ChangeTheGame le recalcule. Renvoie un code d'erreur de la page si la demande ne tient pas.
 */
export function lireDemandeAdhesion(form: FormData, c: Communaute): { demande: DemandeCotisation; profil: string } | { erreur: string; profil: string } {
  const profil = String(form.get("profil") ?? "");
  const code = String(form.get("plan_code") ?? "");
  const formule = formulesDuProfil(c, profil).find((f) => f.code === code);
  if (!formule) return { erreur: "formule", profil };
  const quantites: DemandeQuantites = {};
  for (const q of QUANTITES) {
    if (!formule.choix.quantites?.[q]) continue;
    const n = Number(form.get(q) ?? 0);
    if (!Number.isInteger(n) || n < 0 || n > 500) return { erreur: "quantites", profil };
    quantites[q] = n;
  }
  const solidaire = String(form.get("solidarity_code") ?? "").trim().toUpperCase();
  if (solidaire && !/^[A-Z0-9-]{3,40}$/.test(solidaire)) return { erreur: "solidaire_invalide", profil };
  return {
    profil,
    demande: {
      plan_code: code, ...quantites,
      ...(form.get("auto_renew") === "oui" ? { auto_renew: true as const } : {}),
      ...(solidaire ? { solidarity_code: solidaire } : {}),
    },
  };
}
