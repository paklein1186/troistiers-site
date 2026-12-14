# Besoins des lieux : ChangeTheGame source (fiche pour la session ChangeTheGame)

Décision de PA du 14/12/2026 : **ChangeTheGame est la source des besoins des lieux.** Un besoin vit toujours dans une
quête : « Si un lieu a besoin de bénévoles, ça rentre dans le cadre d'un chantier. La quête est le chantier, les besoins
sont les bénévoles. Idem, une levée de fonds servira la quête rénovations. » Il n'y a donc pas de besoin « de guilde » :
un besoin exprimé par un lieu doit trouver sa quête.

En attendant, troistiers.space fait une **lecture croisée** (PR #184) : besoins des quêtes publiques de la guilde du lieu
d'abord, puis besoins de l'entretien Space2 qui ne les répètent pas.

## Ce qui est demandé à ChangeTheGame

Une fonction `propose_lieu_needs(p_guild_id uuid, p_items jsonb, p_origin text DEFAULT 'space2')`, appelée par Space2
**au nom de la personne** (son jeton CTG, via PostgREST `/rest/v1/rpc/propose_lieu_needs`, clé publique + `Authorization:
Bearer <jeton>`). Elle réutilise la mécanique de `propose_quest_items` (`assistant_proposals`, écran « Mon espace › Mon
assistant ») :

1. **Entrée** : la guilde du lieu (`p_guild_id` = `ctg_entity_id` du lieu dans Space2) et 1 à 20 besoins au format de
   `proposalItemSchema` (`kind: "besoin"`, `title`, `category`, `description` facultative, `source` « Entretien Space2
   du AAAA-MM-JJ », `source_visibility: "interne"`).
2. **Qui peut** : une personne membre de la guilde (sinon rien n'est gardé, raison renvoyée). Le jeton est celui de la
   personne qui a mené l'entretien.
3. **Quête suggérée**, calculée par ChangeTheGame (Space2 ne connaît pas les quêtes) : parmi les quêtes non supprimées
   de la guilde, la plus proche du besoin (titre et description de la quête, besoins déjà ouverts ; même catégorie en
   bonus), au-dessus d'un seuil ; sinon « nouvelle quête » avec un titre proposé (ex. « Bénévoles » → « Chantier
   bénévoles · <lieu> »). La suggestion est gardée dans `payload` (`quest_suggestion: {quest_id | null, title, score}`).
4. **Qui valide** : la proposition attend dans « Mon assistant » ; elle est visible et publiable par
   - la personne qui a mené l'entretien, si elle est responsable (admin) de la quête choisie ou admin de la guilde ;
   - sinon par les **admins de la guilde du lieu** (notification « De nouveaux besoins pour <lieu> attendent »).
   À la validation : choisir la quête suggérée, une autre quête de la guilde, ou **créer la quête** (brouillon, nature
   PROJECT, au nom de qui valide) ; le besoin est alors écrit dans `quest_needs` de cette quête, avec la visibilité de
   la quête. Écarter reste possible.
5. **Jamais publié sans humain** : `propose_lieu_needs` n'applique jamais le mode automatique (`auto_kinds`), même si
   la personne l'a choisi pour les besoins : il faut choisir la quête.
6. **Doublons** : même règle que `save_assistant_proposals` (même titre, même guilde, 90 jours → ignoré) ; et un besoin
   déjà ouvert sur une quête de la guilde avec le même titre est ignoré.
7. **Retour** : `{saved: [{id, title, quest_suggestion}], skipped: [{title, reason}]}` ; Space2 ne fait que journaliser.

Le plus simple côté base : permettre `besoin` sur une guilde dans `assistant_can_propose` / `save_assistant_proposals`
**seulement par cette fonction** (ou un paramètre `p_quest_suggestion`), et ajouter à l'écran « Mon assistant » le choix
de la quête pour une proposition de besoin rattachée à une guilde.

## Ce que fait Space2 (space2, branche `besoins/vers-ctg`)

`src/besoins_ctg.py` : après chaque tour d'entretien mené depuis troistiers.space (réponse écrite ou réponse rapide),
Space2 compare le champ « De quels types de soutien auriez-vous besoin… » (`types_soutien_souhaites`) avant et après ;
les options **nouvellement cochées** (sans « Aucun besoin identifié » ni « Autre ») partent vers `propose_lieu_needs`,
en tâche de fond, avec la précision libre (`demande_specifique`) en description et une catégorie CTG suggérée
(« Structure d'accueil de bénévoles » → `VOLUNTEER`, « Plan financier et pérennisation » → `FUNDING`, etc.).
Seulement si le lieu est relié à sa guilde (`ctg_entity_id`). Un échec n'arrête jamais l'entretien.

**Fermé par défaut** : il faut `CTG_BESOINS_PROPOSES=true` sur Render, **après** la mise en production de
`propose_lieu_needs`. Les besoins déjà déclarés avant l'ouverture ne sont pas envoyés (seuls les nouveaux le sont) ;
une reprise unique pourra être faite à la main si PA le souhaite.

## Ensuite (une fois en production)

- troistiers.space lit les besoins des quêtes de la guilde (déjà fait, #184) ; la part « entretien Space2 » de la lecture
  croisée se vide d'elle-même au fil des validations.
- Space2 pourra afficher sur la fiche du lieu les besoins lus chez CTG plutôt que `besoins_mis_en_avant`.
