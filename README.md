# Police service year-end review: R, SQL and Power BI

By Ian Gault

A practice project: a 2025 year-end crime and calls-for-service review for a police executive. R cleans the data, SQL (DuckDB) removes duplicates and checks data quality, and Power BI does the analysis and dashboard.

> **About the data.** The scenario, neighbourhoods and numbers are synthetic practice material. This project is not affiliated with or produced by any police service.

## The question

The executive needs to decide:

1. which neighbourhoods to prioritise for a 2026 place-based problem-solving initiative, and
2. whether to expand a Mental Health Diversion pilot that routes eligible calls to a crisis line instead of a patrol unit.

The inputs are four raw extracts: crime incidents, calls for service, a neighbourhood lookup with population, and offence severity weights. The brief is in [`TASK_SHEET.md`](TASK_SHEET.md) and the field definitions are in [`DATA_DICTIONARY.md`](DATA_DICTIONARY.md).

## How it fits together

```
data/raw/*.csv
   ↓
R/analysis.R      clean dates, codes and names
   ↓  ↑           (hands tables to DuckDB and gets results back)
sql/*.sql         remove duplicate incidents, count data quality issues,
   ↓              check every row joins to its lookup
data/processed/   one row per incident and per call, plus lookups
   ↓
powerbi/          star-schema model; all metrics are DAX measures
```

- **R** does the text cleaning: mixed date formats, time zones, inconsistent codes and spellings.
- **SQL** does the rules that read naturally as queries: keep the latest version of each incident, count each data quality issue, and confirm nothing will fail to join in Power BI.
- **Power BI** does the analysis. Rates per 100,000, the Severity Index, year-over-year change, clearance rate and median response time are DAX measures, so they respond to slicers.

At this size R could do it all; the SQL steps show how the same rules would run against a production database.

## Data quality log

Problems found in the raw extracts, counted by [`sql/02_data_quality_log.sql`](sql/02_data_quality_log.sql) and saved to [`data/processed/data_quality_log.csv`](data/processed/data_quality_log.csv). `R/analysis.R` refreshes this table on each run.

<!-- DQ_LOG_START -->
| Issue | Table | Rows | Action taken |
|---|---|---:|---|
| Received time in a second format (YYYY/MM/DD h:mm AM/PM) | calls_for_service | 6,859 | Both formats parsed to one datetime |
| Negative response time | calls_for_service | 178 | Sign flipped (medians matched the positive values by priority) |
| Priority written as P1 to P5 | calls_for_service | 4,945 | P removed |
| Dispatched coded 1/0 instead of Y/N | calls_for_service | 20,688 | Both converted to TRUE/FALSE |
| Neighbourhood spelled differently from the lookup | calls_for_service | 8,547 | Spacing, case, periods and Saint/St standardised |
| Occurrence date unreadable or outside 2023 to 2025 | crime_incidents | 6 | Row removed |
| Duplicate or older versions of the same incident | crime_incidents | 383 | Kept the latest record_updated (sql/01_dedupe_incidents.sql) |
| Offence type not matching the severity weights list | crime_incidents | 605 | Spelling and case variants mapped to one label |
| Neighbourhood blank or "Unknown" | crime_incidents | 141 | Filled in from the block_id prefix (the neighbourhood_id) |
| Cleared left blank | crime_incidents | 224 | Treated as not cleared (assumption) |
<!-- DQ_LOG_END -->

Before export, [`sql/03_integrity_checks.sql`](sql/03_integrity_checks.sql) confirms one row per incident and per call, and that every neighbourhood and offence type matches its lookup. The script stops if any check fails.

## Why DuckDB

There are two common ways to run SQL on R data frames:

- **sqldf** copies the data frames into a temporary SQLite database on every query, runs the SQL, and returns a data frame. It's quick for one-off queries. SQLite has no date or time type, so datetimes come back as numbers, and it lacks features like `QUALIFY` and `MEDIAN()`.
- **DuckDB** runs inside R with no server to install. `duckdb_register()` lets it read a data frame without copying it, it keeps dates, times and TRUE/FALSE values, and its SQL is close to PostgreSQL. It uses the same `DBI` functions (`dbConnect()`, `dbGetQuery()`) as connections to SQL Server or PostgreSQL.

This project uses DuckDB because the code then matches how SQL is used against a real database.

**Where DuckDB matters more.** At around 23,000 incidents and 69,000 calls, R handles everything in memory. DuckDB earns its place when:

- **The files are large,** for example millions of rows or a folder of Parquet files. DuckDB can query them where they sit, without loading them into R, and only the results come back:
  ```sql
  SELECT incident_id, COUNT(*) FROM 'data/*.parquet' GROUP BY incident_id
  ```
- **The data lives on a database server.** In a workplace, extracts like these would sit in SQL Server or similar. The SQL runs on the server and R receives the results. The R code changes only at the connection line (for example `dbConnect(odbc::odbc(), ...)` instead of `dbConnect(duckdb())`).

## How to run

Requirements: R 4.1 or later, and Power BI Desktop (Windows).

1. Open `practice.Rproj` in RStudio.
2. Run `R/analysis.R`. It installs any missing packages, cleans the data, runs the SQL and writes `data/processed/`.
3. Open `powerbi/dashboard.pbix`. To refresh from your copy of the data, set the `DataFolder` parameter in Power Query to your local `data/processed/` folder.

`outputs/session_info.txt` records the R and package versions used.

## Repository map

| Path | Contents |
|---|---|
| `R/analysis.R` | Main script: import, cleaning, SQL steps, export |
| `sql/` | Deduplication, data quality log and integrity checks |
| `data/raw/` | Raw extracts |
| `data/processed/` | Cleaned tables loaded by Power BI, plus the data quality log |
| `powerbi/` | Power BI report and dashboard notes |
| `outputs/` | Briefing note (`briefing_note.docx`) and session info |
