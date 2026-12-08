-- Retour en arrière de 20261209120000_chantiers_modele.sql : supprime les chantiers, signaux et le journal de transition.
DROP FUNCTION IF EXISTS public.tableau_rejoindre(uuid), public.paquet_activation(uuid, uuid),
  public.regler_adhesion_chantier(uuid, text, uuid), public.modifier_intention(uuid, text, uuid), public.accepter_cadre(uuid, int, text, uuid),
  public.decider_demande(uuid, boolean, uuid), public.trancher_demande(uuid, boolean, uuid), public.rejoindre_chantier(uuid, int, boolean, text, uuid),
  public.intention_valide(text), public.publier_cadre(uuid, text, jsonb, jsonb, uuid), public.manques_activation(uuid, uuid);
DROP FUNCTION IF EXISTS public.journal_lot(text, uuid), public.noter_transition(text, text, boolean, jsonb, uuid, jsonb, jsonb, jsonb, uuid),
  public.ecrire_action(uuid, text, date, uuid, boolean, uuid, uuid), public.enregistrer_quete_chantier(uuid, uuid, uuid),
  public.peut_activer_quete(uuid, uuid), public.noter_publication_ecrite(uuid, uuid), public.decider_publication(uuid, boolean, text, text, uuid),
  public.proposer_publication(uuid, text, text, text, text, text, uuid, text, jsonb, uuid), public.fusionner_chantiers(uuid, uuid, uuid),
  public.designer_chantier(uuid, uuid, text, uuid), public.qualifier_chantier(uuid, text, text, text, text, uuid),
  public.chantier_depuis_quete(uuid, text, uuid), public.creer_chantier(text, text, uuid, text, text, text, uuid),
  public.traiter_signal(uuid, uuid, uuid), public.nourrir_pilote(uuid, text, text, uuid),
  public.deposer_signal(text, text, text, text, uuid, numeric, jsonb, text, text), public.opportunites_a_saisir(uuid),
  public.salle_attente_signaux(uuid), public.fiche_chantier(uuid, uuid), public.exiger_rang_chantier(uuid, uuid, int),
  public.rang_lecture(text), public.rang_appelant(uuid, uuid), public.rang_chantier(uuid, uuid), public.chantier_actuel(uuid);
DROP TABLE IF EXISTS public.chantier_demandes, public.chantier_cadres, public.reglages_chantiers, public.journal_transition, public.file_publication, public.chantier_actions,
  public.chantier_mises_a_jour, public.signaux, public.chantier_membres, public.chantier_alias, public.chantiers;
