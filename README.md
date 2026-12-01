# Police service year-end review: R, SQL and Power BI

By Ian Gault

A practice data science project: a 2025 year-end crime and calls-for-service review for a municipal police executive, built as an R, SQL (DuckDB) and Power BI pipeline.

> **About the data.** The scenario, neighbourhoods and numbers are synthetic practice material. This project is not affiliated with or produced by the Winnipeg Police Service, and nothing here is an official product.

## The question

The executive needs to decide:

1. which neighbourhoods to prioritise for a 2026 place-based problem-solving initiative, and
2. whether to expand a Mental Health Diversion pilot that routes eligible calls to a crisis line instead of a patrol unit.

The inputs are four raw extracts: crime incidents (RMS), calls for service (CAD), a neighbourhood lookup with population, and offence severity weights. The full brief is in [`TASK_SHEET.md`](TASK_SHEET.md) and the field definitions are in [`DATA_DICTIONARY.md`](DATA_DICTIONARY.md).

## Pipeline

```
data/raw/*.csv
     │
     ▼
R  (R/analysis.R)            clean and standardise: dates, codes, names
     │
     ▼
SQL  (sql/, run in DuckDB)   deduplicate incidents, build the data quality log,
     │                       check integrity, cross-check key figures
     ▼
data/processed/*.csv         one row per incident and per call, plus lookups
     │
     ▼
Power BI  (powerbi/)         star-schema model; every metric is a DAX measure
```

### Why each tool does its part

- **R** handles the messy text work: several date formats, time zones and daylight saving, inconsistent codes and spellings. Packages like lubridate and stringr suit this well.
- **SQL** handles the set-based rules: keeping the latest version of each incident, counting every data quality issue, and checking that every row joins to its lookup table. These read naturally as queries, and DuckDB runs them inside R with no database server. The `.sql` files include plain-language comments on each step.
- **Power BI** does the analysis. Rates per 100,000, the Severity Index, year-over-year change, clearance rate and median response time are all DAX measures, so they respond to slicers. Nothing is pre-aggregated upstream.

The SQL also produces a few cross-check tables in [`outputs/sql_checks/`](outputs/sql_checks/), calculated separately from DAX, to confirm the dashboard figures.

## Data quality log

Every problem found in the raw extracts, how many rows it affected, and what the cleaning did. The counts are calculated by [`sql/02_data_quality_log.sql`](sql/02_data_quality_log.sql) on each run, and this table is regenerated from [`data/processed/data_quality_log.csv`](data/processed/data_quality_log.csv). A matching Power BI page is planned; the steps to build it are in [`powerbi/DASHBOARD_GUIDE.md`](powerbi/DASHBOARD_GUIDE.md) (Page 4).

<!-- DQ_LOG_START -->
| Issue | Table | Rows affected | Action taken |
|---|---|---:|---|
| Received time in a second format (YYYY/MM/DD h:mm AM/PM) | calls_for_service | 6,859 | Both formats parsed to one datetime in Winnipeg local time |
| Received time falls in the skipped spring-forward hour | calls_for_service | 2 | Moved 1 hour ahead to the first valid time |
| Negative response time | calls_for_service | 178 | Sign flipped; medians by priority matched the positive values |
| Priority written with a P prefix (P1 instead of 1) | calls_for_service | 4,945 | Prefix removed; stored as priority 1 to 5 |
| Dispatched coded 1/0 instead of Y/N | calls_for_service | 20,688 | Both codings converted to TRUE/FALSE |
| Call type with inconsistent case or spacing | calls_for_service | 2,066 | Extra spaces removed; title case |
| Neighbourhood name not matching the lookup spelling | calls_for_service | 8,547 | Extra spaces and periods removed; title case; Saint to St |
| Occurrence time in another format (ISO with T/Z, or day-first) | crime_incidents | 4,619 | Parsed to one datetime; Z times treated as local time |
| Occurrence time missing or unreadable | crime_incidents | 3 | Row removed |
| Occurrence date outside 2023 to 2025 | crime_incidents | 3 | Row removed |
| Occurrence time falls in the skipped spring-forward hour | crime_incidents | 1 | Moved 1 hour ahead to the first valid time |
| Offence type spelling or case variant (e.g. B&E, Assualt) | crime_incidents | 605 | Mapped to one standard label |
| Cleared coded Y/N instead of Yes/No | crime_incidents | 11,578 | Both codings converted to TRUE/FALSE |
| Cleared left blank | crime_incidents | 224 | Treated as not cleared (assumption) |
| Neighbourhood name not matching the lookup spelling | crime_incidents | 2,689 | Extra spaces and periods removed; title case; Saint to St |
| Neighbourhood missing or Unknown | crime_incidents | 141 | Filled in from the block_id prefix (the neighbourhood_id); coordinates left blank |
| Exact duplicate rows | crime_incidents | 274 | Removed; one copy kept |
| Several versions of the same incident | crime_incidents | 109 | Kept the version with the latest record_updated |
| Neighbourhood name with inconsistent case, spacing or Saint/St | neighbourhoods | 3 | Same cleaning as the other tables so names join |
<!-- DQ_LOG_END -->

Before export, [`sql/03_integrity_checks.sql`](sql/03_integrity_checks.sql) confirms one row per incident and per call, and that every neighbourhood, district and offence type matches its lookup. The pipeline stops if any check fails.

## How to run

Requirements: R 4.1 or later, and Power BI Desktop (Windows).

1. Open `practice.Rproj` in RStudio.
2. Run `R/analysis.R`. It installs any missing packages (`R/install_packages.R`), cleans the data, runs the SQL, and writes `data/processed/`, `outputs/sql_checks/` and the table above.
3. Optional: run `tests/check_pipeline.R` to verify the outputs.
4. Open `powerbi/WPS_dashboard.pbix`. To refresh from your copy of the data, set the `DataFolder` parameter in Power Query to your local `data/processed/` folder.

From a terminal, run from the project root:

```sh
Rscript R/analysis.R
Rscript tests/check_pipeline.R
```

`outputs/session_info.txt` records the R and package versions used.

## Repository map

| Path | Contents |
|---|---|
| `R/analysis.R` | Main script: import, cleaning, SQL steps, export |
| `R/sql_helpers.R` | Small helpers for running `.sql` files and checking results |
| `sql/01_dedupe_incidents.sql` | Keeps the latest version of each incident |
| `sql/02_data_quality_log.sql` | Builds the data quality log |
| `sql/03_integrity_checks.sql` | Duplicate and lookup checks run before export |
| `sql/checks/` | Cross-check queries for the DAX measures |
| `data/raw/` | Raw extracts |
| `data/processed/` | Cleaned tables loaded by Power BI, plus the data quality log |
| `outputs/` | Cross-check results, session info, briefing note |
| `powerbi/` | Power BI report and dashboard design notes |
| `tests/check_pipeline.R` | Checks run after the pipeline |
