-- 01_dedupe_incidents.sql
--
-- Purpose: keep one row per crime incident.
--   The RMS extract can hold several versions of the same incident
--   (the record was edited after it was first entered). We keep the most
--   recently updated version.
--
-- Input:  crimes_flagged
--   Cleaned incidents from R, one row per raw row. Each row has:
--     row_id          a row number added in R when the raw file was read
--     occurrence_flag 'ok', 'unparseable' or 'out_of_scope' (set in R)
--
-- Output: one column, row_id: the rows to keep.
--   R then filters its own cleaned table to these rows. Returning only
--   row_id keeps the datetime columns out of a round trip through DuckDB,
--   which could hand them back labelled as UTC instead of Winnipeg time.

SELECT
    row_id
FROM crimes_flagged

-- WHERE filters rows BEFORE anything else below runs.
-- Rows with dates we could not read, or dates outside 2023-2025, are
-- dropped here, so they can never be picked as the "latest" version.
WHERE occurrence_flag = 'ok'

-- QUALIFY filters rows AFTER the window function is calculated.
-- It works like WHERE, but for window functions, which WHERE cannot see
-- (WHERE runs before window functions are calculated).
--
-- The window function, read from the inside out:
--   PARTITION BY incident_id
--       splits the rows into groups, one group per incident.
--       Unlike GROUP BY, it does not collapse each group into one row;
--       every row stays, and is only numbered within its group.
--   ORDER BY record_updated DESC, row_id
--       within each group, sorts the newest version first.
--       row_id breaks ties: some rows are exact duplicates, and this makes
--       the pick the same on every run.
--   ROW_NUMBER()
--       numbers the sorted rows 1, 2, 3... within each group.
--
-- "= 1" keeps only the first row of each group: the newest version.
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY incident_id
    ORDER BY record_updated DESC, row_id
) = 1;
