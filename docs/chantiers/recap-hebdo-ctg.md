# Récapitulatif hebdomadaire « À valider » par ChangeTheGame (fiche pour la session CTG)

Décision de PA du 8/12 (3A + B) : les nouveautés du Pilote à valider s'affichent sur le site (compteur sur l'accueil de
l'espace membre, bloc « À valider » de la fiche, page de la coordination) **et** une notification ChangeTheGame les rappelle
une fois par semaine aux référent·es. Le site n'a aucun service d'e-mail : c'est CTG qui notifie.

## Ce que le site demande à CTG

Une action de `guild-quest-sync`, avec la clé du site (`X-Site-Key`) :

```json
{ "action": "notify",
  "notifications": [
    { "profil_id": "<uuid CTG>", "titre": "3 nouveautés à valider",
      "texte": "Le Pilote a repéré du neuf dans « Schémas de développement communaux » : 1 synthèse, 2 besoins.",
      "lien": "https://troistiers.space/membre/projets/<id>#a-valider", "cle": "a-valider:2026-W50:<profil>" } ] }
```

- Seulement vers des membres de la guilde du site (`SITE_SYNC_GUILD_ID`) ; les autres sont ignorés (réponse `etat: "hors_guilde"`).
- `lien` : une adresse du site (`SITE_SYNC_ORIGINS`), jamais ailleurs.
- `cle` : anti-doublon ; une même clé ne notifie qu'une fois.
- Au plus 200 notifications par appel ; type de notification `GUILD_SITE_TO_VALIDATE`, lien profond = `lien`.
- Réponse : `{ "notifications": [{ "cle": "…", "etat": "envoyee" | "deja_envoyee" | "hors_guilde" }] }`.

## Ce que fera le site, une fois l'action livrée

Chaque lundi matin, une notification par référent·e qui a des propositions en attente (une ligne par projet), et une pour
la coordination pour les projets sans référent·e. Rien n'est envoyé quand la file est vide.
