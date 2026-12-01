-- 03_integrity_checks.sql
-- Checks on the final tables before export. Every count should be 0.
-- R stops the script if any is not.
--
-- Inputs: calls, crimes, neighbourhoods, severity_weights (final tables)

-- One row per call and per incident
SELECT 'calls: duplicate event_id' AS check_name,
       COUNT(*) - COUNT(DISTINCT event_id) AS failures
FROM calls

UNION ALL
SELECT 'incidents: duplicate incident_id',
       COUNT(*) - COUNT(DISTINCT incident_id)
FROM crimes

-- Every key matches its lookup table.
-- LEFT JOIN keeps every row on the left, and fills the lookup columns with
-- NULL where there's no match. WHERE ... IS NULL keeps just those rows.
UNION ALL
SELECT 'calls: neighbourhood not in lookup', COUNT(*)
FROM calls c
LEFT JOIN neighbourhoods n ON c.neighbourhood = n.neighbourhood
WHERE n.neighbourhood IS NULL

UNION ALL
SELECT 'incidents: neighbourhood not in lookup', COUNT(*)
FROM crimes c
LEFT JOIN neighbourhoods n ON c.neighbourhood = n.neighbourhood
WHERE n.neighbourhood IS NULL

UNION ALL
SELECT 'incidents: offence_type not in severity weights', COUNT(*)
FROM crimes c
LEFT JOIN severity_weights s ON c.offence_type = s.offence_type
WHERE s.offence_type IS NULL;
