-- Retour en arrière de 20261205100000_permeabilite_a2_envoi.sql (perméabilité, étape 2). La mémoire des envois vers
-- ChangeTheGame est effacée (rien n'est retiré chez ChangeTheGame). regler_registre et declarer_heures restent dans leur
-- version corrigée (plus sûre) ; regler_classes_quete ignore à nouveau « ctg ».
BEGIN;
DROP FUNCTION IF EXISTS public.noter_contenu_ctg(uuid, text, uuid[], uuid[], text);
DROP FUNCTION IF EXISTS public.projets_contenu_ctg();
DROP FUNCTION IF EXISTS public.contenu_ctg(uuid);
ALTER TABLE public.projets DROP COLUMN IF EXISTS ctg_contenu_empreinte, DROP COLUMN IF EXISTS ctg_registre_envoye,
  DROP COLUMN IF EXISTS ctg_taches_envoyees,
  DROP COLUMN IF EXISTS ctg_contenu_le, DROP COLUMN IF EXISTS ctg_contenu_erreur;
ALTER TABLE public.classes_quete DROP COLUMN IF EXISTS code_ctg;
CREATE OR REPLACE FUNCTION public.regler_classes_quete(p jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  k text; v jsonb; t text; r text;
BEGIN
  IF jsonb_typeof(p -> 'classes') <> 'object' THEN
    RAISE EXCEPTION 'classes attendues' USING ERRCODE = 'check_violation';
  END IF;
  DELETE FROM classes_correspondances;
  UPDATE projets SET classe = NULL WHERE classe IS NOT NULL AND NOT (p -> 'classes') ? classe;
  DELETE FROM classes_quete WHERE NOT (p -> 'classes') ? code;
  FOR k, v IN SELECT * FROM jsonb_each(p -> 'classes') LOOP
    INSERT INTO classes_quete (code, libelle, sensibilite, visibilite_ctg, quete_longue, ordre)
    VALUES (k, v ->> 'libelle', v ->> 'sensibilite', v ->> 'visibilite_ctg', COALESCE((v ->> 'quete_longue')::boolean, false),
            COALESCE((v ->> 'ordre')::int, 0))
    ON CONFLICT (code) DO UPDATE SET libelle = EXCLUDED.libelle, sensibilite = EXCLUDED.sensibilite,
      visibilite_ctg = EXCLUDED.visibilite_ctg, quete_longue = EXCLUDED.quete_longue, ordre = EXCLUDED.ordre;
  END LOOP;
  FOR t, v IN SELECT * FROM jsonb_each(COALESCE(p -> 'correspondances', '{}'::jsonb)) LOOP
    IF t NOT IN ('familles', 'chantiers', 'natures') THEN CONTINUE; END IF;
    FOR k, r IN SELECT key, value #>> '{}' FROM jsonb_each(v) LOOP
      INSERT INTO classes_correspondances (type, ref, classe) VALUES (rtrim(t, 's'), k, nullif(r, 'aucune'));
    END LOOP;
  END LOOP;
END;
$$;
COMMIT;
