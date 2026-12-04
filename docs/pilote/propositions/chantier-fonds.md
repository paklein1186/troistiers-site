# Proposition : séparer le chantier FIN en deux (FIN et FONDS)

- **Identifiant** : chantier `FONDS`
- **Demandée par** : PA, Trois-Tiers     **Date** : 2026-12-04     **Décision** : option C (acceptée par PA le 4/12)

> Fiche à transmettre à la session de l'artefact Pilote 3/3. Changement de **données** (un couloir de plus), pas de
> structure : le contrat reste en 1.1 / 1.2, les codes de chantier sont libres (`config.chantiers[].k`).

## Pourquoi
Le chantier FIN mélange deux choses qui n'ont pas la même diffusion :
- **les finances internes** (comptabilité, budget, trésorerie, facturation, salaires) : opérationnel du socle, réservé à
  l'équipe, jamais visible des membres ;
- **la recherche de financements** (dossiers, appels à projets, bailleurs, subventions) : projet structurant, visible des
  membres de la guilde (contenu filtré selon l'accès) sur ChangeTheGame.

## Ce qu'il faut faire dans l'artefact
1. Ajouter un couloir **« Recherche de financements »**, code **`FONDS`**.
2. Déplacer dans ce couloir les tâches et missions de FIN qui relèvent de la recherche de fonds ; laisser dans FIN les
   finances internes.
3. Renommer si besoin le couloir FIN en « Finances internes » (le code `FIN` ne change pas).

## Ce que fait le site (déjà prêt, migration `20261204100000_permeabilite_a1_base.sql`)
- `FIN` → famille « Finances et facturation », classe **socle** (quête réservée à l'équipe) ;
- `FONDS` → famille « Financements et instruments », classe **structurant** (quête semi-sensible) ;
- tant que le tri n'est pas fait, tout reste dans FIN, donc au socle : rien ne sort par erreur. La coordination peut aussi
  reclasser un projet à la main (`regler_classe`).
