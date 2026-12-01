-- 03_integrity_checks.sql
--
-- Purpose: confirm the cleaned tables are safe to load into Power BI.
--   Each check counts rows that break a rule. A count above 0 means the
--   Power BI model would double count, or rows would fail to join to a
--   lookup table and fall out of slicers and rates. R stops the pipeline
--   if any count is above 0 (assert_checks_pass in R/sql_helpers.R).
--
-- Inputs (the final tables, registered from R just before export):
--   calls_final, crimes_final, neighbourhoods_final, severity_final
--
-- Output: columns check_name, failures. One row per check.
--
-- UNION ALL stacks the one-row result of each check into a single table
-- (see sql/02_data_quality_log.sql for a fuller explanation).

------------------------------------------------ one row per event / incident
-- COUNT(*) counts all rows; COUNT(DISTINCT id) counts different IDs.
-- If every ID appears once, the two are equal and the difference is 0.
SELECT 'calls: duplicate event_id' AS check_name,
       CAST(COUNT(*) - COUNT(DISTINCT event_id) AS INTEGER) AS failures
FROM calls_final

UNION ALL
SELECT 'incidents: duplicate incident_id',
       CAST(COUNT(*) - COUNT(DISTINCT incident_id) AS INTEGER)
FROM crimes_final

------------------------------------------------- every key matches a lookup
-- How the "not in lookup" checks work:
--   LEFT JOIN keeps every row of the left table (the fact table), and adds
--   the matching lookup columns where a match exists. Where there is no
--   match, the lookup columns are filled with NULL.
--   WHERE n.neighbourhood IS NULL then keeps only the rows with no match.
-- (A plain JOIN would silently drop the unmatched rows instead, which is
-- the problem we want to catch.)

UNION ALL
SELECT 'calls: neighbourhood not in lookup',
       CAST(COUNT(*) AS INTEGER)
FROM calls_final AS c
LEFT JOIN neighbourhoods_final AS n
       ON c.neighbourhood = n.neighbourhood
WHERE n.neighbourhood IS NULL

UNION ALL
SELECT 'incidents: neighbourhood not in lookup',
       CAST(COUNT(*) AS INTEGER)
FROM crimes_final AS c
LEFT JOIN neighbourhoods_final AS n
       ON c.neighbourhood = n.neighbourhood
WHERE n.neighbourhood IS NULL

-- District: the lookup has one row per neighbourhood, so each district
-- appears many times. SELECT DISTINCT district gives one row per district,
-- so the join does not multiply rows.
UNION ALL
SELECT 'calls: district not in lookup',
       CAST(COUNT(*) AS INTEGER)
FROM calls_final AS c
LEFT JOIN (SELECT DISTINCT district FROM neighbourhoods_final) AS d
       ON c.district = d.district
WHERE d.district IS NULL

UNION ALL
SELECT 'incidents: district not in lookup',
       CAST(COUNT(*) AS INTEGER)
FROM crimes_final AS c
LEFT JOIN (SELECT DISTINCT district FROM neighbourhoods_final) AS d
       ON c.district = d.district
WHERE d.district IS NULL

UNION ALL
SELECT 'incidents: offence_type not in severity weights',
       CAST(COUNT(*) AS INTEGER)
FROM crimes_final AS c
LEFT JOIN severity_final AS s
       ON c.offence_type = s.offence_type
WHERE s.offence_type IS NULL;
