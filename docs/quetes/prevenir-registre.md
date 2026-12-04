# Prévenir les personnes avant leur apparition sur une quête (décision de PA du 4/12, option B)

Tant que l'information préalable automatique (palier 3) n'existe pas, la coordination prévient à la main les personnes
inscrites au registre d'un projet relié à une quête, **avant d'ouvrir l'interrupteur** `CTG_PUBLICATION_AUTO`.

## Qui prévenir

Les personnes du registre des projets reliés automatiquement à une quête (`projets_contenu_ctg()` puis `contenu_ctg(projet)` › `registre`).
Requête à lancer dans l'éditeur SQL de la base Trois-Tiers :

```sql
SELECT p.titre AS projet, pe.nom, pe.email, r ->> 'niveau' AS niveau
FROM jsonb_array_elements_text(public.projets_contenu_ctg()) AS id
JOIN projets p ON p.id = id::uuid
CROSS JOIN LATERAL jsonb_array_elements(public.contenu_ctg(p.id) -> 'registre') AS r
JOIN personnes pe ON pe.id = (r ->> 'user_id')::uuid
ORDER BY pe.nom, p.titre;
```

## Message type

> Bonjour,
>
> Le projet « [titre] » auquel vous participez va apparaître comme quête de la guilde Trois-Tiers sur ChangeTheGame.
> Vous y figurerez comme [suivi / contributeur·rice / membre de l'équipe / pilote] : les membres qui ont accès à la quête
> verront votre nom et les tâches qui vous sont confiées (jamais les notes internes ni le budget).
>
> Si vous préférez ne pas y apparaître, répondez simplement à ce message d'ici le [date] : nous vous retirerons du
> registre, sans conséquence sur votre place dans le projet.
>
> L'équipe de coordination de Trois-Tiers

Une personne qui refuse : la retirer du registre du projet avant l'ouverture (elle n'est alors pas envoyée).
