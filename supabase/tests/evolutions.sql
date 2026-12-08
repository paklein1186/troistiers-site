-- File « À valider » : nouveautés du Pilote sur un projet qualifié, validées par le référent ou la coordination.
\set QUIET 1
\pset format unaligned
\pset tuples_only on
\set export `cat tests/fixtures/pilote-v1-1-exemple.json`
SET ROLE service_role;
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a1', 'coord@ex.org', 'Coordination', 'equipe', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a2', 'adh@ex.org', 'Adhérente', 'adherent', NULL);
SELECT public.synchroniser_personne('00000000-0000-0000-0000-0000000000a4', 'ref@ex.org', 'Référente', 'adherent', NULL);
INSERT INTO badge_attributions (personne_id, badge_code, source) VALUES ('00000000-0000-0000-0000-0000000000a1', 'coordination', 'manuel') ON CONFLICT DO NOTHING;
SELECT public.importer_pilote_missions('pilote-x', :'export'::jsonb) IS NOT NULL;
RESET ROLE;
CREATE FUNCTION pg_temp.ok(quoi text, got text, attendu text) RETURNS text LANGUAGE sql AS $$
  SELECT CASE WHEN got = attendu THEN 'OK ' ELSE 'KO ' END || quoi || ' : ' || COALESCE(got, '∅')
    || CASE WHEN got = attendu THEN '' ELSE '   (attendu : ' || attendu || ')' END $$;
CREATE FUNCTION pg_temp.essai(p_sql text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  EXECUTE p_sql INTO r; RETURN COALESCE(r, '∅');
EXCEPTION WHEN insufficient_privilege OR check_violation OR no_data_found THEN RETURN 'refusé';
END $$;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA pg_temp TO PUBLIC;
\set coord '''00000000-0000-0000-0000-0000000000a1'''
\set adh '''00000000-0000-0000-0000-0000000000a2'''
\set ref '''00000000-0000-0000-0000-0000000000a4'''
CREATE TEMP TABLE n (k text, v text); GRANT ALL ON n TO PUBLIC;
SET ROLE service_role;
SELECT public.capter_missions_pilote(:coord) >= 0;
INSERT INTO n SELECT 'champ', (c ->> 'id') FROM jsonb_array_elements(public.salle_champs(:coord) -> 'champs') c WHERE c ->> 'provenance' = 'pilote' ORDER BY c ->> 'titre' LIMIT 1;
INSERT INTO n SELECT 'c', public.qualifier_champ((SELECT v FROM n WHERE k = 'champ')::uuid, NULL, 'gt', 'membres', :coord)::text;
INSERT INTO n SELECT 'p', (SELECT projet_id::text FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid);
\set p '(SELECT v FROM n WHERE k = ''p'')::uuid'
SELECT public.designer_equipe_projet(:p, :ref, 'referent', :coord);
SELECT pg_temp.ok('premier passage : mémorisé, rien à valider', public.capter_evolutions_pilote()::text, '0');
SELECT pg_temp.ok('second passage sans changement : rien', public.capter_evolutions_pilote()::text, '0');
-- Le Pilote apprend du neuf : contexte, une demande, une tâche portée par l'adhérente.
UPDATE public.projets SET fiche = fiche || jsonb_build_object('contexte', 'Nouveau contexte après la réunion du 8/12.',
  'demandes', COALESCE(fiche ->> 'demandes', '') || E'\n- Trouver une salle à Namur') WHERE id = :p;
SET tt.import = 'oui';
INSERT INTO public.taches (projet_id, ref_externe, titre, statut, responsables) VALUES (:p, 't-neuve', 'Écrire la note de cadrage', 'a_faire', ARRAY[:adh::uuid]);
RESET tt.import;
SELECT pg_temp.ok('quatre nouveautés : synthèse, besoin, personne, tâche', public.capter_evolutions_pilote()::text, '4');
SELECT pg_temp.ok('types en attente', (SELECT string_agg(x ->> 'type', ',' ORDER BY x ->> 'type') FROM jsonb_array_elements(public.evolutions_projet(:p, :ref) -> 'en_attente') x),
  'besoin,personne,synthese,tache');
SELECT pg_temp.ok('adhérente : ne voit pas la file', COALESCE(public.evolutions_projet(:p, :adh)::text, '∅'), '∅');
SELECT pg_temp.ok('référente : compteur sur son accueil', (SELECT x ->> 'n' FROM jsonb_array_elements(public.mes_evolutions_a_valider(:ref)) x), '4');
SELECT pg_temp.ok('coordination : compteur', public.nb_evolutions_a_valider(:coord)::text, '4');
-- Décisions.
INSERT INTO n SELECT ev.type, ev.id::text FROM public.evolutions_projet ev WHERE ev.projet_id = :p AND ev.statut = 'en_attente';
SELECT pg_temp.ok('adhérente : ne décide pas', pg_temp.essai(format('SELECT public.decider_evolution(%L, %L, NULL, %L)', (SELECT v FROM n WHERE k = 'synthese'), 'valider', :adh)), 'refusé');
SELECT public.commenter_evolution((SELECT v FROM n WHERE k = 'synthese')::uuid, 'Je reformule un peu.', :ref);
SELECT public.decider_evolution((SELECT v FROM n WHERE k = 'synthese')::uuid, 'valider', 'Contexte reformulé.', :ref);
SELECT pg_temp.ok('synthèse corrigée appliquée', (SELECT synthese FROM public.chantiers WHERE id = (SELECT v FROM n WHERE k = 'c')::uuid), 'Contexte reformulé.');
SELECT public.decider_evolution((SELECT v FROM n WHERE k = 'besoin')::uuid, 'valider', NULL, :ref);
SELECT pg_temp.ok('besoin créé, non public', (SELECT titre || ',' || public FROM public.besoins_projet WHERE projet_id = :p ORDER BY cree_le DESC LIMIT 1), 'Trouver une salle à Namur,false');
SELECT public.decider_evolution((SELECT v FROM n WHERE k = 'personne')::uuid, 'valider', NULL, :coord);
SELECT pg_temp.ok('personne ajoutée comme partie prenante', (SELECT role FROM public.chantier_membres WHERE chantier_id = (SELECT v FROM n WHERE k = 'c')::uuid AND personne_id = :adh), 'partie_prenante');
SELECT public.decider_evolution((SELECT v FROM n WHERE k = 'tache')::uuid, 'ecarter', NULL, :ref);
SELECT pg_temp.ok('déjà traitée : refusé', pg_temp.essai(format('SELECT public.decider_evolution(%L, %L, NULL, %L)', (SELECT v FROM n WHERE k = 'tache'), 'valider', :ref)), 'refusé');
SELECT pg_temp.ok('file vide, quatre décisions avec le commentaire',
  (SELECT jsonb_array_length(e -> 'en_attente') || ',' || jsonb_array_length(e -> 'decidees') || ','
          || (SELECT count(*) FROM jsonb_array_elements(e -> 'decidees') d, jsonb_array_elements(d -> 'commentaires') k)
   FROM public.evolutions_projet(:p, :ref) e), '0,4,1');
-- Le contexte change deux fois avant décision : seule la dernière version reste.
UPDATE public.projets SET fiche = fiche || '{"contexte": "Version 2"}' WHERE id = :p;
SELECT public.capter_evolutions_pilote();
UPDATE public.projets SET fiche = fiche || '{"contexte": "Version 3"}' WHERE id = :p;
SELECT public.capter_evolutions_pilote();
SELECT pg_temp.ok('une seule synthèse en attente, la dernière', (SELECT string_agg(x ->> 'apres', ',') FROM jsonb_array_elements(public.evolutions_projet(:p, :ref) -> 'en_attente') x), 'Version 3');
