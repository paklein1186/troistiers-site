/// <reference path="../.astro/types.d.ts" />

declare namespace App {
  interface Locals {
    utilisateur: import("./lib/acces").Utilisateur | null;
    /** « en » pour la version anglaise (/en/…, src/lib/traduction.ts) ; absent = français. */
    langue?: "fr" | "en";
  }
}
