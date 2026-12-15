#!/usr/bin/env bash
# Lance les tests de la base Trois-Tiers sur un serveur Postgres 16 de TEST (jamais la base de production).
# Chaque lot est testé sur une base vide qui lui est propre, avec les migrations jusqu'à ce lot :
#   socle.sql (lot 1) : migrations du lot 1 ;  lot2.sql et lot3.sql : toutes les migrations.
# Usage : PG_TEST_URL=postgres://postgres@localhost:5432/postgres scripts/tester-base.sh
# (PG_TEST_URL : une connexion qui a le droit de créer et supprimer des bases.)
set -euo pipefail
: "${PG_TEST_URL:?Indiquez dans PG_TEST_URL une connexion à un serveur Postgres de test}"
cd "$(dirname "$0")/.."
base_de_test() { psql "$PG_TEST_URL" -q -c "DROP DATABASE IF EXISTS $1" -c "CREATE DATABASE $1" >/dev/null; }
url_de() { python3 -c "import sys,urllib.parse as u; p=u.urlsplit(sys.argv[1]); print(f'{p.scheme}://{p.netloc}/{sys.argv[2]}' + (f'?{p.query}' if p.query else ''))" "$PG_TEST_URL" "$1"; }
total=""
lancer() {   # lancer <base> <fichier de test> <migrations…>
  local base=$1 test=$2; shift 2
  base_de_test "$base"
  local args=(-f supabase/tests/socle_stubs.sql)
  for m in "$@"; do args+=(-f "$m"); done
  args+=(-f "$test")
  local sortie
  sortie=$(psql "$(url_de "$base")" -q -v ON_ERROR_STOP=1 "${args[@]}" 2>&1 | grep -E '^(OK|KO)|ERROR' || true)
  echo "== $test"; echo "$sortie"; echo
  total+="$sortie"$'\n'
}
lancer tt_test_lot1 supabase/tests/socle.sql supabase/migrations/20261123120000_socle.sql supabase/migrations/20261123120100_reglages_initiaux.sql
lancer tt_test_lot2 supabase/tests/lot2.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_lot3 supabase/tests/lot3.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_pilote supabase/tests/pilote.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_missions supabase/tests/pilote_missions.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_contrat supabase/tests/pilote_contrat.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_retours supabase/tests/pilote_retours.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_v11 supabase/tests/pilote_v1_1.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_visibilite supabase/tests/quetes_visibilite.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_nouvelles supabase/tests/quetes_nouvelles.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_besoins supabase/tests/quetes_besoins.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_a_classer supabase/tests/quetes_a_classer.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_badges_ctg supabase/tests/badges_ctg.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_adhesion supabase/tests/adhesion_simplifiee.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_transparents supabase/tests/publication_transparents.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_type_taille supabase/tests/type_taille.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_salle supabase/tests/salle_attente.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_demandes supabase/tests/demandes_badges.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_reprise supabase/tests/reprise_odoo.sql $(ls supabase/migrations/*.sql | sort)
# Badges du Handbook : la migration est appliquée par le test lui-même, sur des données d'avant, puis défaite.
lancer tt_test_handbook supabase/tests/badges_handbook.sql $(ls supabase/migrations/*.sql | sort | grep -v badges_handbook)
lancer tt_test_salle_existants supabase/tests/salle_attente_existants.sql \
  $(ls supabase/migrations/*.sql | sort | awk '$0 < "supabase/migrations/20261128210000"') supabase/tests/salle_attente_existants_donnees.sql \
  $(ls supabase/migrations/*.sql | sort | awk '$0 >= "supabase/migrations/20261128210000"')
lancer tt_test_messages supabase/tests/messages_site.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_com supabase/tests/pilote_communications.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_permeabilite supabase/tests/permeabilite.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_perm_envoi supabase/tests/permeabilite_envoi.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_perm_retours supabase/tests/permeabilite_retours.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_perm_site supabase/tests/permeabilite_site.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_affichage supabase/tests/pilote_affichage.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_traduction supabase/tests/brouillons_traduction.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_resumes_auto supabase/tests/resumes_a_rediger.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_chantiers supabase/tests/chantiers.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_identites supabase/tests/identites.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_espace_coord supabase/tests/espace_coordination.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_champs supabase/tests/champs.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_champs_quetes supabase/tests/champs_quetes.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_propositions supabase/tests/propositions.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_projets_equipe supabase/tests/projets_equipe.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_activation_quete supabase/tests/activation_quete.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_evolutions supabase/tests/evolutions.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_gestes_quete supabase/tests/gestes_quete.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_activation_referent supabase/tests/activation_referent.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_activation_complete supabase/tests/activation_complete.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_territoires supabase/tests/identites_territoires.sql $(ls supabase/migrations/*.sql | sort)
lancer tt_test_a_soutenir supabase/tests/projets_a_soutenir.sql $(ls supabase/migrations/*.sql | sort)
echo "$(grep -c '^OK' <<<"$total") vérifications réussies, $(grep -c -E '^KO|ERROR' <<<"$total") en échec."
! grep -q -E '^KO|ERROR' <<<"$total"
