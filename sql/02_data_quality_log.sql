-- 02_data_quality_log.sql
-- One row per data quality issue: how many rows it affected and what the
-- cleaning in R did about it.
--
-- Inputs: calls_raw, crimes_raw (raw CSVs), crimes_flagged (incidents with
--         occurrence_flag), neighbourhoods, severity_weights (cleaned lookups)
--
-- Each issue is its own SELECT returning one row. UNION ALL stacks them
-- into one table. Every SELECT needs the same columns in the same order.
-- ("table" is in double quotes because TABLE is a reserved word in SQL.)

-- Calls for service
SELECT 'Received time in a second format (YYYY/MM/DD h:mm AM/PM)' AS issue,
       'calls_for_service' AS "table",
       COUNT(*) AS rows_affected,
       'Both formats parsed to one datetime' AS action_taken
FROM calls_raw
WHERE received_datetime LIKE '%M'   -- ends in AM or PM

UNION ALL
SELECT 'Negative response time', 'calls_for_service', COUNT(*),
       'Sign flipped (medians matched the positive values by priority)'
FROM calls_raw
WHERE response_minutes < 0

UNION ALL
SELECT 'Priority written as P1 to P5', 'calls_for_service', COUNT(*),
       'P removed'
FROM calls_raw
WHERE priority LIKE 'P%'            -- starts with P

UNION ALL
SELECT 'Dispatched coded 1/0 instead of Y/N', 'calls_for_service', COUNT(*),
       'Both converted to TRUE/FALSE'
FROM calls_raw
WHERE dispatched IN ('1', '0')

UNION ALL
SELECT 'Neighbourhood spelled differently from the lookup', 'calls_for_service', COUNT(*),
       'Spacing, case, periods and Saint/St standardised'
FROM calls_raw
WHERE neighbourhood NOT IN (SELECT neighbourhood FROM neighbourhoods)

-- Crime incidents
UNION ALL
SELECT 'Occurrence date unreadable or outside 2023 to 2025', 'crime_incidents', COUNT(*),
       'Row removed'
FROM crimes_flagged
WHERE occurrence_flag <> 'ok'

UNION ALL
-- COUNT(*) counts rows; COUNT(DISTINCT incident_id) counts different IDs.
-- The difference is the number of extra rows for the same incident.
SELECT 'Duplicate or older versions of the same incident', 'crime_incidents',
       COUNT(*) - COUNT(DISTINCT incident_id),
       'Kept the latest record_updated (sql/01_dedupe_incidents.sql)'
FROM crimes_flagged
WHERE occurrence_flag = 'ok'

UNION ALL
SELECT 'Offence type not matching the severity weights list', 'crime_incidents', COUNT(*),
       'Spelling and case variants mapped to one label'
FROM crimes_raw
WHERE offence_type NOT IN (SELECT offence_type FROM severity_weights)

UNION ALL
SELECT 'Neighbourhood blank or "Unknown"', 'crime_incidents', COUNT(*),
       'Filled in from the block_id prefix (the neighbourhood_id)'
FROM crimes_raw
WHERE neighbourhood IS NULL OR lower(trim(neighbourhood)) = 'unknown'

UNION ALL
SELECT 'Cleared left blank', 'crime_incidents', COUNT(*),
       'Treated as not cleared (assumption)'
FROM crimes_raw
WHERE cleared IS NULL;
