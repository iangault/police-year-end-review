# Design: R + SQL (DuckDB) + Power BI portfolio pipeline

Date: 2026-12-01

## Intent

Turn this practice assessment into a portfolio piece for a CV and personal website. A reader browsing the repo should see a clear pipeline where each tool does work it is suited to:

- **R** cleans and standardises the raw extracts.
- **SQL (DuckDB)** deduplicates, builds the data quality log, and runs integrity and cross-check queries.
- **Power BI** models the data and computes every metric in DAX.

The owner is fairly new to SQL, so the SQL must be readable and heavily commented.

## Goals

- A `sql/` folder of standalone `.sql` files, each with plain-language comments explaining what each clause does (for example `UNION ALL`, `QUALIFY`, window functions, `LEFT JOIN`).
- A data quality log (`issue`, `table`, `rows_affected`, `action_taken`) computed by SQL each run, exported as CSV, shown in the README and on a Power BI page.
- A README written for a portfolio reader: what the project is, the pipeline, why each tool does its part, how to run it, and the data quality log.

## Non-goals

- No change to the Power BI data model. The four processed CSVs keep the same names, columns and row counts.
- No metrics computed in SQL or R for Power BI to display. DAX keeps rates, severity index, YoY, clearance and medians.
- No new dimension tables.

## Anti-goals (would count as failure even if it runs)

- SQL that exists only to show SQL and duplicates R work without a reason.
- Processed CSVs that differ from today's, breaking the existing `.pbix`.
- Uncommented or hard-to-follow SQL.
- The repo looking like an official WPS product. The data is synthetic; the README says so.

## Approaches considered

1. **SQL for deduplication, data quality and checks; DAX for metrics (chosen).** Each tool does natural work; the Power BI model is unchanged.
2. **SQL summary tables that Power BI displays.** Shows more SQL but removes the DAX work, which is the main Power BI skill on show, and breaks the task rule against pre-calculating. Rejected.
3. **SQL builds new star-schema dimension tables.** More modelling in SQL, but requires manual rework of relationships and measures in Power BI. Rejected by the owner.

Engine: **DuckDB** over sqldf. It runs in-process with no server, uses the same `DBI` calls as SQL Server/PostgreSQL, keeps timestamp and boolean types, and supports `QUALIFY` and `MEDIAN()`.

## Design

Three pieces, each reviewable on its own.

### Piece 1: SQL layer in the R pipeline

- Add `duckdb` (and `DBI`) to `R/install_packages.R`.
- In `R/analysis.R`, before cleaning, add a `row_id` to each raw table so a raw row can be matched to its cleaned version. R cleaning stays as it is, up to (not including) the incident deduplication.
- Open an in-memory DuckDB connection and register the raw and cleaned data frames.
- A small R helper runs a `.sql` file: `run_sql(con, "sql/<file>.sql")`.
- `sql/01_dedupe_incidents.sql`: keep the latest `record_updated` per `incident_id` using `QUALIFY ROW_NUMBER() OVER (...) = 1`. Replaces the dplyr `group_by/arrange/slice` step. The existing order is kept: out-of-scope and unparseable dates are removed before deduplication.
  - The query returns only the `row_id`s to keep; R filters its cleaned table to those rows. This keeps datetimes out of a round trip through DuckDB, which could return them labelled as UTC and change the exported text. (Builder's call.)
  - The current `distinct()` must ignore `row_id`, or it stops removing exact duplicates.
  - Output is sorted by `incident_id` to match the current export order.
- `sql/02_data_quality_log.sql`: one `SELECT` per issue, stacked with `UNION ALL`, counting affected rows by comparing raw to cleaned rows on `row_id` / keys. Issues are those the script already handles (date formats, unparseable and out-of-scope dates, DST-shifted times, negative response times, coded Y/N/1/0 and Yes/No fields, `cleared` blank treated as not cleared, priority prefix, call type casing, offence type spelling, neighbourhood name variants, exact duplicate rows, multiple versions per incident).
- `sql/03_integrity_checks.sql`: one row per `event_id` and `incident_id`; every neighbourhood, district and offence type matches its lookup. R stops with a clear message if any check fails.
- `sql/checks/*.sql`: a few queries that compute values Power BI also shows (incident counts by category and year, median response by priority and year, 2025 rate per 100k by neighbourhood), written to `outputs/sql_checks/` for comparison against the DAX results. These are for verification only and are not loaded into Power BI.
- Exports stay in R `write_csv` (keeps the existing local-time datetime formatting). New export: `data/processed/data_quality_log.csv`.
- Every `.sql` file opens with a header comment (purpose, inputs, output) and has inline comments on each clause a SQL beginner might not know.

**Done when:** the script runs top to bottom; the four existing processed CSVs are byte-identical to the current versions (checked against copies saved before the change); the data quality log CSV exists with a row per issue.

### Piece 2: README for a portfolio reader

- Plain description of the scenario, with a note that the data is synthetic practice material.
- Pipeline overview (text diagram: raw CSV, R cleaning, DuckDB SQL, processed CSV, Power BI).
- Why each tool does its part.
- How to run.
- Data quality log table. R regenerates this table between two marker comments in the README each run, so it stays in step with the CSV (builder's call).
- Repo map, including the `sql/` folder.

### Piece 3: Power BI data quality page (owner builds by hand)

- Steps added to `powerbi/DASHBOARD_GUIDE.md`: load `data_quality_log.csv` as a standalone table (no relationships), add a page with a table visual and a short text box explaining the log.
- The owner makes the change in Power BI Desktop; Claude cannot edit `.pbix` files.

## Constraints

- No database server; DuckDB in-memory only.
- Processed CSV schemas must not change.
- Datetimes stay in America/Winnipeg local time on export.

## Left to the builder

- Exact wording of issue labels and comments.
- Which cross-check queries to include beyond the three named.
- Whether to commit `report.html` and `Rplots.pdf` (6.7 MB of EDA output) is the owner's call; flag it, don't remove it.
