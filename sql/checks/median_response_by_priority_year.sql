-- median_response_by_priority_year.sql
--
-- Purpose: median response time by priority and year, to check the
--   Power BI [Median Response Time] measure (task B5a). Written to
--   outputs/sql_checks/ for comparison only; NOT loaded into Power BI.
--
-- Input:  calls_final (one row per call, after cleaning; negative
--         response times already corrected in R)
-- Output: year, priority, calls_with_time, median_response_minutes

SELECT
    -- received_date is a plain date with no time zone, so the year can't
    -- shift the way it could with a datetime read as UTC.
    year(received_date)       AS year,
    priority,
    -- COUNT(column) counts only rows where that column is not missing
    COUNT(response_minutes)   AS calls_with_time,
    -- MEDIAN is the middle value. Like other aggregate functions, it
    -- skips missing (NULL) values, e.g. calls that were never dispatched.
    MEDIAN(response_minutes)  AS median_response_minutes
FROM calls_final
GROUP BY year(received_date), priority
ORDER BY year, priority;
