-- 01_dedupe_incidents.sql
-- Keep one row per incident: drop rows with unusable dates, then keep the
-- most recently updated version of each incident.
--
-- Input: crimes_flagged (cleaned incidents from R, with occurrence_flag)

SELECT *
FROM crimes_flagged
WHERE occurrence_flag = 'ok'

-- QUALIFY is like WHERE, but for window functions. (WHERE runs before
-- window functions are calculated, so it can't filter on them.)
--   PARTITION BY incident_id      number the rows separately for each incident
--   ORDER BY record_updated DESC  newest version first
--   ROW_NUMBER() = 1              keep only the newest
QUALIFY ROW_NUMBER() OVER (PARTITION BY incident_id ORDER BY record_updated DESC) = 1

ORDER BY incident_id;
