# Traduction des brouillons en français

Décision de PA du 4/12/2026 (option C, « à faire perpétuellement ») : les résumés et enjeux en brouillon qui ne sont
pas en français (quêtes nées en anglais sur ChangeTheGame, reprises telles quelles) sont traduits par une **tâche
planifiée du compte de PA** : une session Claude, plusieurs fois par jour. Elle les réécrit **en brouillon** ; la
validation reste humaine, sur `/membre/projets/brouillons`.

- Le site n'appelle toujours aucun modèle (décision du 4/12, option A).
- La tâche ne lit que les brouillons non validés : ni notes, ni tâches, ni budget.
- Le titre n'est pas traduit : il suit la quête de ChangeTheGame.
- Un brouillon vu n'est relu que s'il change (empreinte `projets.brouillon_langue_vue`). Si une personne le modifie
  pendant que la tâche traduit, rien n'est écrasé (`traduire_brouillon` renvoie `change`).

## Accès (pas la clé serveur)

La tâche n'a que la **clé publique** de la base et une **clé de traduction** propre, envoyée dans l'en-tête
`x-traduction-key`. La base n'en garde que l'empreinte. Deux fonctions seulement l'acceptent :
`brouillons_a_traduire()` et `traduire_brouillon(projet, empreinte, resume, enjeux)`
(migration `20261208100000_brouillons_traduction.sql`, retour en arrière dans `supabase/rollbacks/`).

## Mise en place (une fois)

1. SQL Editor de la base Trois-Tiers : appliquer `supabase/migrations/20261208100000_brouillons_traduction.sql`.
2. Toujours dans le SQL Editor : `SELECT public.creer_cle_service('traduction');` affiche la clé une seule fois.
   La copier dans le formulaire sécurisé que Claude ouvre (« secret réseau » de l'environnement Claude, hôte
   `djbvypinnoblgnuueonr.supabase.co`, en-tête `x-traduction-key`). Ne jamais la coller dans la conversation.
3. Claude règle la clé publique de la base (variable `TT_BASE_CLE_PUBLIQUE` de l'environnement) et crée la tâche planifiée.

Changer la clé : relancer l'étape 2 (l'ancienne cesse aussitôt de marcher), puis remplacer le secret réseau.
Arrêter : désactiver la tâche planifiée, ou `DELETE FROM public.cles_service WHERE nom = 'traduction';`.

## Ce que fait chaque passage

```sh
curl -s -X POST https://djbvypinnoblgnuueonr.supabase.co/rest/v1/rpc/brouillons_a_traduire \
  -H "apikey: $TT_BASE_CLE_PUBLIQUE" -H "x-traduction-key: remplace-par-le-proxy" -H "Content-Type: application/json" -d '{}'
```

Pour chaque brouillon : s'il est déjà en français, `traduire_brouillon` avec `resume` et `enjeux` à `null` (marqué vu) ;
sinon, la traduction française fidèle (même longueur, pas d'ajout).
