-- incidents_by_category_year.sql
--
-- Purpose: incident counts by year and offence category, to check the
--   Power BI [Incident Count] measure (task B1). Written to
--   outputs/sql_checks/ for comparison only; NOT loaded into Power BI.
--
-- Input:  crimes_final (one row per incident, after cleaning)
-- Output: year, offence_category, incidents

SELECT
    -- year() takes the year from a date. We use occurrence_date (a plain
    -- date with no time zone) rather than occurrence_datetime: DuckDB may
    -- read datetimes as UTC, which would move late-evening Dec 31 events
    -- into the next year.
    year(occurrence_date) AS year,
    offence_category,
    COUNT(*)              AS incidents
FROM crimes_final
-- GROUP BY collapses the rows into one row per year and category;
-- COUNT(*) then counts the rows in each group.
GROUP BY year(occurrence_date), offence_category
ORDER BY year, offence_category;
