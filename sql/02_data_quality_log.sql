-- 02_data_quality_log.sql
--
-- Purpose: build the data quality log. One row per problem found in the
--   raw extracts, with how many rows it affected and what the R cleaning
--   did about it. The counts are recalculated on every run, so the log
--   stays correct if the raw data changes.
--
-- Inputs (registered from R; every table has row_id, the raw row number):
--   calls_raw, crimes_raw, neighbourhoods_raw   the raw CSVs as read
--   calls_clean, neighbourhoods_clean           after R cleaning
--   crimes_flagged                              incidents after R cleaning,
--                                               before rows were removed
--   Cleaned tables also carry:
--     dst_shifted      TRUE if the time fell in the skipped spring-forward hour
--     occurrence_flag  'ok', 'unparseable' or 'out_of_scope' (incidents only)
--
-- Output: columns issue, table, rows_affected, action_taken.
--
-- How it is built:
--   Each issue is its own small SELECT that returns exactly one row.
--   UNION ALL stacks those rows into one result, top to bottom.
--     - Every SELECT must return the same columns in the same order.
--     - The column names come from the first SELECT.
--     - "ALL" keeps every row. Plain UNION would also remove duplicate
--       rows, which we never want here (and it is slower).
--
-- Notes on syntax used below:
--   "table" is in double quotes because TABLE is a reserved word in SQL.
--     Double quotes mark a column name; single quotes mark text.
--   CAST(x AS INTEGER) turns COUNT's large-number type into a plain integer.
--   a IS DISTINCT FROM b is "a is not equal to b", except it also treats
--     NULL (missing) safely: NULL vs a value counts as different, and
--     NULL vs NULL counts as the same. A plain <> would return NULL instead.
--   JOIN ... USING (row_id) pairs each raw row with its cleaned version
--     by matching row_id.

-- The outer SELECT puts the rows in a fixed order (ord) and then leaves
-- ord out of the result. The UNION ALL block inside the brackets is a
-- subquery: a query whose result is used like a table.
SELECT issue, "table", rows_affected, action_taken
FROM (

    ---------------------------------------------------------------- calls
    SELECT 1 AS ord,
           'Received time in a second format (YYYY/MM/DD h:mm AM/PM)' AS issue,
           'calls_for_service' AS "table",
           -- regexp_full_match is TRUE when the whole text fits the
           -- pattern; \d means one digit. NOT keeps the rows that don't fit.
           CAST(COUNT(*) AS INTEGER) AS rows_affected,
           'Both formats parsed to one datetime in Winnipeg local time' AS action_taken
    FROM calls_raw
    WHERE NOT regexp_full_match(received_datetime, '\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}')

    UNION ALL
    SELECT 2, 'Received time falls in the skipped spring-forward hour',
           'calls_for_service', CAST(COUNT(*) AS INTEGER),
           'Moved 1 hour ahead to the first valid time'
    FROM calls_clean
    WHERE dst_shifted

    UNION ALL
    SELECT 3, 'Negative response time', 'calls_for_service',
           CAST(COUNT(*) AS INTEGER),
           'Sign flipped; medians by priority matched the positive values'
    FROM calls_raw
    WHERE response_minutes < 0

    UNION ALL
    -- LIKE 'P%' matches text starting with P (% means "anything after")
    SELECT 4, 'Priority written with a P prefix (P1 instead of 1)',
           'calls_for_service', CAST(COUNT(*) AS INTEGER),
           'Prefix removed; stored as priority 1 to 5'
    FROM calls_raw
    WHERE priority LIKE 'P%'

    UNION ALL
    SELECT 5, 'Dispatched coded 1/0 instead of Y/N', 'calls_for_service',
           CAST(COUNT(*) AS INTEGER),
           'Both codings converted to TRUE/FALSE'
    FROM calls_raw
    WHERE dispatched IN ('1', '0')

    UNION ALL
    SELECT 6, 'Call type with inconsistent case or spacing', 'calls_for_service',
           CAST(COUNT(*) AS INTEGER),
           'Extra spaces removed; title case'
    FROM calls_raw AS r
    JOIN calls_clean AS c USING (row_id)
    WHERE r.call_type IS DISTINCT FROM c.call_type

    UNION ALL
    SELECT 7, 'Neighbourhood name not matching the lookup spelling',
           'calls_for_service', CAST(COUNT(*) AS INTEGER),
           'Extra spaces and periods removed; title case; Saint to St'
    FROM calls_raw AS r
    JOIN calls_clean AS c USING (row_id)
    WHERE r.neighbourhood IS DISTINCT FROM c.neighbourhood

    ------------------------------------------------------------ incidents
    UNION ALL
    SELECT 8, 'Occurrence time in another format (ISO with T/Z, or day-first)',
           'crime_incidents', CAST(COUNT(*) AS INTEGER),
           'Parsed to one datetime; Z times treated as local time'
    FROM crimes_raw
    WHERE NOT regexp_full_match(occurrence_datetime, '\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}')
      -- leave out values that could not be read at all (counted in ord 9)
      AND row_id NOT IN (SELECT row_id FROM crimes_flagged
                         WHERE occurrence_flag = 'unparseable')

    UNION ALL
    SELECT 9, 'Occurrence time missing or unreadable', 'crime_incidents',
           CAST(COUNT(*) AS INTEGER), 'Row removed'
    FROM crimes_flagged
    WHERE occurrence_flag = 'unparseable'

    UNION ALL
    SELECT 10, 'Occurrence date outside 2023 to 2025', 'crime_incidents',
           CAST(COUNT(*) AS INTEGER), 'Row removed'
    FROM crimes_flagged
    WHERE occurrence_flag = 'out_of_scope'

    UNION ALL
    SELECT 11, 'Occurrence time falls in the skipped spring-forward hour',
           'crime_incidents', CAST(COUNT(*) AS INTEGER),
           'Moved 1 hour ahead to the first valid time'
    FROM crimes_flagged
    WHERE dst_shifted

    UNION ALL
    SELECT 12, 'Offence type spelling or case variant (e.g. B&E, Assualt)',
           'crime_incidents', CAST(COUNT(*) AS INTEGER),
           'Mapped to one standard label'
    FROM crimes_raw AS r
    JOIN crimes_flagged AS c USING (row_id)
    WHERE r.offence_type IS DISTINCT FROM c.offence_type

    UNION ALL
    SELECT 13, 'Cleared coded Y/N instead of Yes/No', 'crime_incidents',
           CAST(COUNT(*) AS INTEGER),
           'Both codings converted to TRUE/FALSE'
    FROM crimes_raw
    WHERE cleared IN ('Y', 'N')

    UNION ALL
    SELECT 14, 'Cleared left blank', 'crime_incidents',
           CAST(COUNT(*) AS INTEGER),
           'Treated as not cleared (assumption)'
    FROM crimes_raw
    WHERE cleared IS NULL

    UNION ALL
    SELECT 15, 'Neighbourhood name not matching the lookup spelling',
           'crime_incidents', CAST(COUNT(*) AS INTEGER),
           'Extra spaces and periods removed; title case; Saint to St'
    FROM crimes_raw AS r
    JOIN crimes_flagged AS c USING (row_id)
    WHERE r.neighbourhood IS DISTINCT FROM c.neighbourhood
      -- rows filled in from block_id are counted separately (ord 16)
      AND NOT c.neighbourhood_recovered

    UNION ALL
    SELECT 16, 'Neighbourhood missing or Unknown', 'crime_incidents',
           CAST(COUNT(*) AS INTEGER),
           'Filled in from the block_id prefix (the neighbourhood_id); coordinates left blank'
    FROM crimes_flagged
    WHERE neighbourhood_recovered

    UNION ALL
    -- Exact duplicates: total rows minus the number of different rows.
    -- SELECT DISTINCT keeps one copy of each different row.
    -- * EXCLUDE (row_id) means "every column except row_id"; row_id is
    -- unique on every row, so including it would hide the duplicates.
    SELECT 17, 'Exact duplicate rows', 'crime_incidents',
           CAST(COUNT(*) - (SELECT COUNT(*)
                            FROM (SELECT DISTINCT * EXCLUDE (row_id)
                                  FROM crimes_raw)) AS INTEGER),
           'Removed; one copy kept'
    FROM crimes_raw

    UNION ALL
    -- Extra versions: among usable rows (exact duplicates set aside), the
    -- number of rows minus the number of different incident IDs.
    SELECT 18, 'Several versions of the same incident', 'crime_incidents',
           CAST((SELECT COUNT(*)
                 FROM (SELECT DISTINCT * EXCLUDE (row_id)
                       FROM crimes_flagged
                       WHERE occurrence_flag = 'ok'))
                - COUNT(DISTINCT incident_id) AS INTEGER),
           'Kept the version with the latest record_updated'
    FROM crimes_flagged
    WHERE occurrence_flag = 'ok'

    ------------------------------------------------------- neighbourhoods
    UNION ALL
    SELECT 19, 'Neighbourhood name with inconsistent case, spacing or Saint/St',
           'neighbourhoods', CAST(COUNT(*) AS INTEGER),
           'Same cleaning as the other tables so names join'
    FROM neighbourhoods_raw AS r
    JOIN neighbourhoods_clean AS c USING (row_id)
    WHERE r.neighbourhood IS DISTINCT FROM c.neighbourhood

)
ORDER BY ord;
