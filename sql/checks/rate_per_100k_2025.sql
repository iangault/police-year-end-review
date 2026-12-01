-- rate_per_100k_2025.sql
--
-- Purpose: 2025 incidents per 100,000 residents by neighbourhood, to check
--   the Power BI [Rate per 100k] measure (task B2). Written to
--   outputs/sql_checks/ for comparison only; NOT loaded into Power BI.
--
-- Inputs: neighbourhoods_final (lookup with population),
--         crimes_final (one row per incident)
-- Output: neighbourhood, district, population, incidents_2025, rate_per_100k

-- WITH defines a named temporary result (a "CTE") that the main query
-- below can use like a table. Here: 2025 incident counts per neighbourhood.
WITH incidents_2025 AS (
    SELECT neighbourhood, COUNT(*) AS incidents
    FROM crimes_final
    WHERE year(occurrence_date) = 2025
    GROUP BY neighbourhood
)

SELECT
    n.neighbourhood,
    n.district,
    n.population,
    -- COALESCE returns the first value that isn't NULL. Neighbourhoods
    -- with no 2025 incidents have no row in incidents_2025, so the join
    -- gives NULL; COALESCE turns that into 0.
    COALESCE(i.incidents, 0) AS incidents_2025,
    -- DuckDB's / gives a decimal result (5 / 2 = 2.5), so no extra casting
    -- is needed. round(x, 1) keeps one decimal place.
    round(COALESCE(i.incidents, 0) / n.population * 100000, 1) AS rate_per_100k
-- LEFT JOIN from the lookup keeps every neighbourhood, including any
-- with no incidents.
FROM neighbourhoods_final AS n
LEFT JOIN incidents_2025 AS i
       ON n.neighbourhood = i.neighbourhood
ORDER BY rate_per_100k DESC;
