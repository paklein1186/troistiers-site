-- Badges du Handbook (3/12) : la migration convertit des données d'avant, et le retour en arrière les remet.
-- Lancé par scripts/tester-base.sh avec toutes les migrations SAUF badges_handbook, qui est appliquée ici (\i).
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
CREATE FUNCTION pg_temp.badges(p uuid) RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(badge_code || COALESCE('@' || to_char(fin, 'YYYY-MM-DD'), ''), ' ' ORDER BY badge_code), 'aucun')
  FROM badge_attributions WHERE personne_id = p AND statut = 'actif' $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;

-- Avant : une alliée (N3), un lieu à deux formules (membre lieu + citoyen), une accompagnante, une financeuse, une
-- adhérente déjà convertie qui portait aussi « membre sympathisant » sans fin.
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a001', 'allie@ex.org', 'Alliée', 'partenaire_allie', '2027-06-01');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a002', 'lieu@ex.org', 'Lieu', 'lieu', '2027-03-01', ARRAY['citoyen'], '[]');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a003', 'acc@ex.org', 'Accompagnante', 'accompagnant_freelance', '2027-09-01');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a004', 'fin@ex.org', 'Financeuse', 'observateur', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a005', 'adh@ex.org', 'Adhérente', 'adherent', '2027-01-01');
RESET ROLE;
INSERT INTO badge_attributions (personne_id, badge_code, source, statut, motif)
VALUES ('00000000-0000-0000-0000-00000000a004', 'financeur', 'manuel', 'actif', 'accordé par la coordination'),
       ('00000000-0000-0000-0000-00000000a005', 'membre_sympathisant', 'changethegame', 'actif', 'ancien') ON CONFLICT DO NOTHING;
SELECT pg_temp.ok('avant : alliée en N3', public.niveau_reseau('00000000-0000-0000-0000-00000000a001')::text, '3');
SELECT pg_temp.ok('avant : lieu', pg_temp.badges('00000000-0000-0000-0000-00000000a002'), 'citoyen_soutenant membre_lieu@2027-03-01');

\i supabase/migrations/20261203160000_badges_handbook.sql

SELECT pg_temp.ok('alliée : Adhérent, même fin', pg_temp.badges('00000000-0000-0000-0000-00000000a001'), 'adherent@2027-06-01');
SELECT pg_temp.ok('alliée : N2 (plus de N3 pour les partenaires)', public.niveau_reseau('00000000-0000-0000-0000-00000000a001')::text, '2');
SELECT pg_temp.ok('lieu à deux formules : un seul Adhérent, sans fin (l''une n''en avait pas)', pg_temp.badges('00000000-0000-0000-0000-00000000a002'), 'adherent');
SELECT pg_temp.ok('accompagnante : Adhérent, la carte réseau archivée', pg_temp.badges('00000000-0000-0000-0000-00000000a003'), 'adherent@2027-09-01');
SELECT pg_temp.ok('financeuse : Financeur gardé, N3', pg_temp.badges('00000000-0000-0000-0000-00000000a004') || ' N' || public.niveau_reseau('00000000-0000-0000-0000-00000000a004'), 'financeur observateur N3');
SELECT pg_temp.ok('adhérente déjà convertie : Adhérent prolongé (sans fin)', pg_temp.badges('00000000-0000-0000-0000-00000000a005'), 'adherent');
SELECT pg_temp.ok('anciens badges de statut retirés', (SELECT count(*)::text FROM badge_types WHERE code IN ('citoyen_soutenant','membre_sympathisant','membre_lieu','allie','partenaire_territorial')), '0');
SELECT pg_temp.ok('attributions archivées', (SELECT count(*)::text FROM badge_attributions_archive WHERE motif_archive = 'handbook_3_12'), '5');
SELECT pg_temp.ok('accompagnant = carte contextuelle', (SELECT famille || '/' || niveau FROM badge_types WHERE code = 'accompagnant'), 'contextuel/3');
SELECT pg_temp.ok('effectif N2, financeur fonction N3', (SELECT string_agg(code || '/' || famille || '/' || niveau, ' ' ORDER BY code) FROM badge_types WHERE code IN ('effectif','financeur')), 'effectif/statut/2 financeur/fonction/3');
SELECT pg_temp.ok('tous les profils payants → Adhérent', (SELECT string_agg(profil || '=' || badge_code, ' ' ORDER BY profil) FROM profils_badges WHERE badge_code <> 'adherent'), 'observateur=observateur');
SELECT pg_temp.ok('le profil equipe donne Adhérent', (SELECT badge_code FROM profils_badges WHERE profil = 'equipe'), 'adherent');

-- Après : la recopie de CTG ne remet rien d'ancien ; Financeur n'est jamais touché par elle.
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a004', 'fin@ex.org', 'Financeuse', 'observateur', NULL, ARRAY[]::text[], '[]');
SELECT public.synchroniser_personne('00000000-0000-0000-0000-00000000a001', 'allie@ex.org', 'Alliée', 'adherent', '2027-06-01', ARRAY[]::text[], '[]');
RESET ROLE;
SELECT pg_temp.ok('recopie : financeur gardé', pg_temp.badges('00000000-0000-0000-0000-00000000a004'), 'financeur observateur');
SELECT pg_temp.ok('recopie : alliée reste adhérente', pg_temp.badges('00000000-0000-0000-0000-00000000a001'), 'adherent@2027-06-01');

\i supabase/rollbacks/20261203160000_badges_handbook.sql

SELECT pg_temp.ok('retour : alliée retrouve Allié', pg_temp.badges('00000000-0000-0000-0000-00000000a001'), 'allie@2027-06-01');
SELECT pg_temp.ok('retour : alliée en N3', public.niveau_reseau('00000000-0000-0000-0000-00000000a001')::text, '3');
SELECT pg_temp.ok('retour : lieu', pg_temp.badges('00000000-0000-0000-0000-00000000a002'), 'citoyen_soutenant membre_lieu@2027-03-01');
SELECT pg_temp.ok('retour : accompagnante', pg_temp.badges('00000000-0000-0000-0000-00000000a003'), 'accompagnant@2027-09-01');
SELECT pg_temp.ok('retour : adhérente déjà convertie', pg_temp.badges('00000000-0000-0000-0000-00000000a005'), 'adherent@2027-01-01 membre_sympathisant');
SELECT pg_temp.ok('retour : accompagnant redevenu statut', (SELECT famille || '/' || niveau FROM badge_types WHERE code = 'accompagnant'), 'statut/3');
SELECT pg_temp.ok('retour : profil lieu → Membre lieu', (SELECT badge_code FROM profils_badges WHERE profil = 'lieu'), 'membre_lieu');

-- La migration se relance après un retour en arrière.
\i supabase/migrations/20261203160000_badges_handbook.sql
SELECT pg_temp.ok('relancée : alliée de nouveau adhérente', pg_temp.badges('00000000-0000-0000-0000-00000000a001'), 'adherent@2027-06-01');
