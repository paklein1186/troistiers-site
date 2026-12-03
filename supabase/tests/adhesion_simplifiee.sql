-- Adhésion simplifiée (3/12) : formule unique « adherent », badges d'appartenance et payeur recopiés de CTG.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
CREATE FUNCTION pg_temp.appart() RETURNS text LANGUAGE sql AS $$
  SELECT COALESCE(string_agg(entite_nom || '/' || statut || CASE WHEN referent THEN '/referent' ELSE '' END, ' ' ORDER BY entite_nom), 'aucune')
  FROM appartenances WHERE personne_id = '00000000-0000-0000-0000-0000000000e1' $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000e1', 'e1@ex.org', 'E1', 'adherent', '2027-12-03');
SELECT public.recopier_adhesion('00000000-0000-0000-0000-0000000000e1',
  '[{"ctg":"GUILD","id":"g-1","nom":"La Ferme du Bois","nature":"lieu","statut":"validee","referent":false,"territoire_id":"t1","territoire_nom":"Dinant","depuis":"2026-12-03","fin":null},
    {"ctg":"COMPANY","id":"c-2","nom":"Atelier Dupont","nature":"acteur_prive","statut":"en_attente","referent":true}]',
  '{"type":"entite","ctg":"COMPANY","id":"c-9","nom":"GAL Condroz","destination":"tiers","fin":"2027-12-03"}', true);
RESET ROLE;
SELECT pg_temp.ok('formule adherent → badge Adhérent', (SELECT string_agg(badge_code, ' ') FROM badge_attributions
  WHERE personne_id = '00000000-0000-0000-0000-0000000000e1' AND statut = 'actif'), 'adherent');
SELECT pg_temp.ok('niveau réseau 2', public.niveau_reseau('00000000-0000-0000-0000-0000000000e1')::text, '2');
SELECT pg_temp.ok('appartenances recopiées', pg_temp.appart(), 'Atelier Dupont/en_attente/referent La Ferme du Bois/validee');
SELECT pg_temp.ok('payeur gardé (siège offert par un GAL)', (SELECT payeur ->> 'nom' FROM personnes WHERE id = '00000000-0000-0000-0000-0000000000e1'), 'GAL Condroz');
SET ROLE service_role;
-- CTG ne renvoie pas encore les champs : rien n'est touché.
SELECT public.recopier_adhesion('00000000-0000-0000-0000-0000000000e1', NULL, NULL, false);
RESET ROLE;
SELECT pg_temp.ok('champs absents : rien ne change', pg_temp.appart(), 'Atelier Dupont/en_attente/referent La Ferme du Bois/validee');
SET ROLE service_role;
-- L'entreprise est confirmée, le lieu n'est plus renvoyé ; la personne paie désormais elle-même.
SELECT public.recopier_adhesion('00000000-0000-0000-0000-0000000000e1',
  '[{"ctg":"COMPANY","id":"c-2","nom":"Atelier Dupont","nature":"acteur_prive","statut":"validee","referent":true}]', NULL, true);
RESET ROLE;
SELECT pg_temp.ok('liste remplacée', pg_temp.appart(), 'Atelier Dupont/validee/referent');
SELECT pg_temp.ok('payeur retiré', COALESCE((SELECT payeur::text FROM personnes WHERE id = '00000000-0000-0000-0000-0000000000e1'), 'aucun'), 'aucun');
SELECT pg_temp.ok('personne inconnue : rien', public.recopier_adhesion('00000000-0000-0000-0000-0000000000ff', '[]', NULL, false)::text, '0');
SET ROLE anon;
SELECT pg_temp.ok('lecture directe refusée au public', (SELECT count(*)::text FROM appartenances), '0');
RESET ROLE;
