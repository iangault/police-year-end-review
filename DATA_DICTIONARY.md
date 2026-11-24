---
title: "Data Dictionary: Practice Extract"
subtitle: "Synthetic data. RMS and CAD extracts pulled 2026-01-05."
---

# crime_incidents.csv (RMS)

One row per incident **version**. When an incident is reclassified after review, a new version is written with a later `record_updated` date. The extract can also contain duplicate rows.

| Field | Description |
|---|---|
| `incident_id` | Unique incident identifier |
| `occurrence_datetime` | When the incident occurred. Source systems write three formats: `YYYY-MM-DD HH:MM:SS`, `YYYY-MM-DDTHH:MM:SSZ`, and **`DD/MM/YYYY HH:MM`** (day first) |
| `report_date` | Date the incident was reported to police |
| `record_updated` | Date this version of the record was written |
| `offence_category` | Violent / Property / Other |
| `offence_type` | Offence type. Should match `severity_weights.csv` |
| `neighbourhood` | Neighbourhood of occurrence (free text from the field report) |
| `district` | Patrol district |
| `block_id` | Micro-place identifier (a street segment or block) |
| `lat`, `lon` | Approximate location (offset for privacy) |
| `cleared` | Whether the incident is cleared (solved). Y/N |

**Extract notes:** The scope is incidents that occurred from 2023-01-01 to 2025-12-31 **and** were reported by the extract date.

# calls_for_service.csv (CAD)

| Field | Description |
|---|---|
| `event_id` | Unique CAD event identifier |
| `received_datetime` | When the call was received |
| `call_type` | Call type as coded by the call-taker |
| `priority` | 1 (most urgent) to 5 |
| `dispatched` | Whether a unit was dispatched |
| `disposition` | Outcome code |
| `response_minutes` | Minutes from call received to first unit on scene (dispatched calls only) |
| `neighbourhood`, `district` | Location of the event |

**Extract notes:**
- On **2025-03-01** CAD introduced a new call type, *Wellness Check*.
- The **Mental Health Diversion pilot** began **2025-06-01**. Diverted calls have the disposition *Referred - Crisis Line*.

# neighbourhoods.csv

| Field | Description |
|---|---|
| `neighbourhood_id` | Neighbourhood key |
| `neighbourhood` | Official name |
| `district` | Patrol district |
| `population` | Residential population (latest estimate) |
| `centroid_lat`, `centroid_lon` | Neighbourhood centroid |

# severity_weights.csv

| Field | Description |
|---|---|
| `offence_category`, `offence_type` | Offence |
| `severity_weight` | Seriousness weight (higher = more serious) |
