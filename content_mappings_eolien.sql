-- Crée un mapping de contenu (nomenclatures) par défaut pour chaque protocole éolien
-- (suivi_mortalite, suivi_acoustique, prospection_gite, efficacite_observateur, test_persistance).
-- Les protocoles non installés comme destination d'import sont simplement ignorés.
-- Pour chaque champ nomenclature de la destination (bib_fields.mnemonique non nul),
-- les valeurs acceptées dans le fichier sont :
--   * le cd_nomenclature        -> lui-même
--   * le label_default          -> cd_nomenclature
--   * le mnemonique             -> cd_nomenclature
-- En cas de collision de clé, le cd_nomenclature l'emporte.
-- Les ids créés sont affichés à la fin : à reporter dans DEFAULT_VALUE_MAPPINGS.

BEGIN;

WITH dest AS (
    SELECT id_destination, code
    FROM gn_imports.bib_destinations
    WHERE code IN ('suivi_mortalite', 'suivi_acoustique', 'prospection_gite',
                   'efficacite_observateur', 'test_persistance')
),
keys AS (
    -- priorité : 1 = mnemonique, 2 = label, 3 = code (le dernier agrégé gagne)
    SELECT DISTINCT d.id_destination, t.mnemonique AS type_mnemo, k.key, n.cd_nomenclature, k.prio
    FROM dest d
    JOIN gn_imports.bib_fields f
      ON f.id_destination = d.id_destination AND f.mnemonique IS NOT NULL
    JOIN ref_nomenclatures.bib_nomenclatures_types t ON t.mnemonique = f.mnemonique
    JOIN ref_nomenclatures.t_nomenclatures n ON n.id_type = t.id_type AND n.active
    CROSS JOIN LATERAL (
        VALUES (n.mnemonique, 1), (n.label_default, 2), (n.cd_nomenclature, 3)
    ) AS k(key, prio)
    WHERE k.key IS NOT NULL AND k.key <> ''
),
per_type AS (
    SELECT id_destination, type_mnemo,
           jsonb_object_agg(key, cd_nomenclature ORDER BY prio) AS vals
    FROM keys
    GROUP BY id_destination, type_mnemo
),
per_dest AS (
    SELECT id_destination, jsonb_object_agg(type_mnemo, vals) AS vals
    FROM per_type
    GROUP BY id_destination
),
ins AS (
    INSERT INTO gn_imports.t_mappings (id_destination, label, type, active, public)
    SELECT d.id_destination, 'Nomenclatures par défaut - ' || d.code, 'CONTENT', true, true
    FROM dest d
    JOIN per_dest p USING (id_destination)
    RETURNING id, id_destination
)
INSERT INTO gn_imports.t_contentmappings (id, values)
SELECT ins.id, p.vals::json
FROM ins
JOIN per_dest p USING (id_destination);

SELECT d.code AS destination, m.id AS id_mapping, m.label
FROM gn_imports.t_mappings m
JOIN gn_imports.bib_destinations d USING (id_destination)
WHERE m.type = 'CONTENT'
  AND d.code IN ('suivi_mortalite', 'suivi_acoustique', 'prospection_gite',
                   'efficacite_observateur', 'test_persistance');

COMMIT;
