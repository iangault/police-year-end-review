# SQL Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a commented DuckDB SQL layer (deduplication, data quality log, integrity checks, cross-checks) to the R pipeline, a portfolio README, and Power BI steps for a data quality page, without changing the four processed CSVs.

**Architecture:** `R/analysis.R` stays the entry point and keeps all cleaning and exports. It opens an in-memory DuckDB connection, registers raw and cleaned data frames, and runs `.sql` files from `sql/` through small helpers in `R/sql_helpers.R`. Verification lives in `tests/check_pipeline.R`, run after the pipeline.

**Tech Stack:** R (tidyverse, lubridate, janitor), DuckDB + DBI, Power BI Desktop (manual step).

**Spec:** `docs/superpowers/specs/2026-12-01-sql-pipeline-design.md`

## Global Constraints

- The four processed CSVs (`data/processed/calls_for_service.csv`, `crime_incidents.csv`, `neighbourhoods.csv`, `severity_weights.csv`) stay byte-identical. Check: `git diff --quiet data/processed/` after a run.
- No metrics computed for Power BI in SQL or R. Cross-check outputs go to `outputs/sql_checks/` and are not loaded into Power BI.
- Datetimes stay America/Winnipeg local time on export; exports stay in R `write_csv`.
- Every `.sql` file starts with a header comment (purpose, inputs, output) and has a plain-language comment on each clause a SQL beginner may not know (`UNION ALL`, `QUALIFY`, `ROW_NUMBER() OVER`, `PARTITION BY`, `LEFT JOIN`, `EXCLUDE`, subqueries, `CAST`).
- Data quality log columns, in order: `issue`, `table`, `rows_affected`, `action_taken`.
- DuckDB in-memory only, no server.
- Run commands from the project root: `Rscript R/analysis.R` then `Rscript tests/check_pipeline.R`.
- Running the script rewrites `Rplots.pdf` and `outputs/session_info.txt`. Don't commit changes to those unless a task says so; stage files by name.

## Review Focus

1. `row_id` leaking into exported CSVs: every export drops it. Pinned by the `git diff` check in Tasks 2 to 6.
2. `row_id` changing existing duplicate logic: the calls `duplicated()` check and any `distinct()` must exclude `row_id`. Pinned in Task 2 (dedup output unchanged) and Task 3 (exact duplicate count matches R).
3. Year boundaries shifting in DuckDB: timestamps may be read as UTC, moving late-evening Dec 31 events into the next year. All SQL year/month logic uses the date-only columns (`occurrence_date`, `received_date`). Pinned in Task 5 (2025 total matches R).
4. An integrity check failing on today's data: do not change cleaning to make it pass (that would change the CSVs). Stop and report to the owner. Covered in Task 4 Step 4.
5. Re-running the pipeline duplicating the README table: the update must replace the block between markers. Pinned in Task 6 (idempotency check).

---

### Task 1: Baseline and DuckDB setup

**Files:**
- Modify: `R/install_packages.R`
- Create: `R/sql_helpers.R`, `tests/check_pipeline.R`

**Interfaces:**
- Produces: `run_sql(con, path) -> data.frame` (reads the file with `readr::read_file`, runs `DBI::dbGetQuery`).

- [ ] **Step 1:** Run `Rscript R/analysis.R`, then `git status --short data/processed/`. Expected: no output (today's script reproduces the committed CSVs). If files differ, stop and report; the baseline is not reliable.
- [ ] **Step 2:** Add `"duckdb", "DBI"` to `packages` in `R/install_packages.R`; run `Rscript R/install_packages.R`. Expected: `Rscript -e 'library(duckdb)'` exits 0.
- [ ] **Step 3:** Create `tests/check_pipeline.R` with the first check: `source("R/sql_helpers.R")`, connect to in-memory DuckDB, `stopifnot(run_sql(con, <temp file containing "SELECT 42 AS x">)$x == 42)`, and the CSV check `stopifnot(system("git diff --quiet data/processed/") == 0)`. Ends with `cat("All checks passed\n")`. Run it. Expected: FAIL, `run_sql` not found.
- [ ] **Step 4:** Implement `run_sql` in `R/sql_helpers.R`, with a short comment on what it does.
- [ ] **Step 5:** Run `Rscript tests/check_pipeline.R`. Expected: `All checks passed`.
- [ ] **Step 6:** Commit: `git commit -m "Add DuckDB setup and run_sql helper"`.

### Task 2: Deduplicate incidents in SQL

**Files:**
- Modify: `R/analysis.R` (Import section; crime_incidents date and "Report updated" sections; calls duplicate check; Export section)
- Create: `sql/01_dedupe_incidents.sql`
- Modify: `tests/check_pipeline.R`

**Interfaces:**
- Consumes: `run_sql`.
- Produces: in `R/analysis.R`, a DuckDB connection `con`; each raw table has `row_id` (integer, `row_number()`, first column) added right after `clean_names`; registered tables `crimes_flagged` (cleaned incidents with `occurrence_flag`, before any filter); `sql/01_dedupe_incidents.sql` returns one column `row_id`.

- [ ] **Step 1:** Add to `tests/check_pipeline.R`: read `data/processed/crime_incidents.csv`; `stopifnot(!anyDuplicated(ci$incident_id))`; `stopifnot(!"row_id" %in% names(ci))`; and `stopifnot(file.exists("sql/01_dedupe_incidents.sql"))`. Run. Expected: FAIL on the file check.
- [ ] **Step 2:** In `R/analysis.R`: add `row_id` to raw tables; source `R/sql_helpers.R` after `rm(list = ls())`; open `con <- dbConnect(duckdb())`; make the calls duplicate check exclude `row_id`; keep the flagged incidents (before `filter`) as `crimes_flagged` and register it with `duckdb_register`.
- [ ] **Step 3:** Write `sql/01_dedupe_incidents.sql`. Rule: rows where `occurrence_flag = 'ok'`, keep one per `incident_id` with `QUALIFY ROW_NUMBER() OVER (PARTITION BY incident_id ORDER BY record_updated DESC, row_id) = 1`; select `row_id` only. Comments explain `WHERE` runs before `QUALIFY`, what a window function and `PARTITION BY` do, why `row_id` breaks ties (exact duplicate rows), and why only `row_id` is returned (keeps datetimes out of DuckDB).
- [ ] **Step 4:** Replace the dplyr `distinct/group_by/arrange/slice` step: filter `crimes_flagged` to the returned `row_id`s, then the existing `select/rename/mutate`, then `arrange(incident_id)`, and drop `row_id` from all four tables before export.
- [ ] **Step 5:** Run `Rscript R/analysis.R && Rscript tests/check_pipeline.R`. Expected: `All checks passed` (includes the byte-identical CSV check).
- [ ] **Step 6:** Commit: `git commit -m "Deduplicate incidents with DuckDB SQL"`.

### Task 3: Data quality log

**Files:**
- Create: `sql/02_data_quality_log.sql`
- Modify: `R/analysis.R` (register tables, run query, export), `tests/check_pipeline.R`

**Interfaces:**
- Consumes: `con`, `row_id`, `crimes_flagged`.
- Produces: `dq_log` data frame and `data/processed/data_quality_log.csv` (columns `issue`, `table`, `rows_affected`, `action_taken`). Registered tables: `calls_raw`, `crimes_raw`, `neighbourhoods_raw` (raw, with `row_id`), `calls_clean` (cleaned calls with `row_id`), `crimes_flagged`, `neighbourhoods_clean`. R adds a logical `dst_shifted` column to calls and incidents (TRUE where the parsed time fell in the skipped DST hour), since that logic lives in R.

- [ ] **Step 1:** Add to `tests/check_pipeline.R`: read the log CSV; `stopifnot(identical(names(dq), c("issue","table","rows_affected","action_taken")))`; `stopifnot(all(dq$rows_affected >= 0))`; and three counts recomputed independently in R from `data/raw/`: negative `response_minutes` rows, exact duplicate incident rows among in-scope rows, and rows with blank `cleared`, each equal to the matching log row. Run. Expected: FAIL, file missing.
- [ ] **Step 2:** Write `sql/02_data_quality_log.sql`: one `SELECT` per issue stacked with `UNION ALL`, raw joined to cleaned on `row_id` where a before/after comparison is needed. A comment block at the top explains `UNION ALL` (stacks result rows; every `SELECT` needs the same columns in the same order; `ALL` keeps every row, where plain `UNION` would drop duplicates). Quote the column name `"table"` and explain why (reserved word). Issues and how each is counted:
  - calls: datetime not in `YYYY-MM-DD HH:MM:SS` form (`regexp_full_match` on the raw text); `dst_shifted`; negative `response_minutes`; `priority` with a `P` prefix; `dispatched` coded `1`/`0`; `call_type` changed by cleaning; `neighbourhood` changed by cleaning.
  - crimes: datetime not in standard form; `occurrence_flag = 'unparseable'`; `occurrence_flag = 'out_of_scope'`; `dst_shifted`; `offence_type` changed by cleaning; `cleared` coded `Y`/`N`; `cleared` blank (action: treated as not cleared); `neighbourhood` changed by cleaning; exact duplicate rows (`COUNT(*)` minus count of `SELECT DISTINCT * EXCLUDE (row_id)`, in-scope rows); extra versions of one incident (in-scope distinct rows minus distinct `incident_id`).
  - neighbourhoods: `neighbourhood` changed by cleaning.
  `action_taken` text matches what the script does. Keep rows with a zero count.
- [ ] **Step 3:** In `R/analysis.R`, register the tables, `dq_log <- run_sql(con, "sql/02_data_quality_log.sql")`, print it, and `write_csv(dq_log, "data/processed/data_quality_log.csv")`.
- [ ] **Step 4:** Run `Rscript R/analysis.R && Rscript tests/check_pipeline.R`. Expected: `All checks passed`.
- [ ] **Step 5:** Commit: `git commit -m "Build data quality log in SQL"`.

### Task 4: Integrity checks

**Files:**
- Create: `sql/03_integrity_checks.sql`
- Modify: `R/sql_helpers.R`, `R/analysis.R`, `tests/check_pipeline.R`

**Interfaces:**
- Produces: `sql/03_integrity_checks.sql` returns columns `check_name` (text), `failures` (integer), one row per check. `assert_checks_pass(results) -> invisible(TRUE)`; stops with a message naming each check whose `failures > 0`. Registered final tables: `calls_final`, `crimes_final`, `neighbourhoods_final`, `severity_final`.

- [ ] **Step 1:** Add to `tests/check_pipeline.R`: `assert_checks_pass(data.frame(check_name = "a", failures = 0L))` returns TRUE; `tryCatch(assert_checks_pass(data.frame(check_name = "dup_ids", failures = 2L)), error = function(e) grepl("dup_ids", conditionMessage(e)))` is TRUE. Run. Expected: FAIL, function not found.
- [ ] **Step 2:** Implement `assert_checks_pass` in `R/sql_helpers.R`.
- [ ] **Step 3:** Write `sql/03_integrity_checks.sql` with checks: duplicate `event_id` in calls; duplicate `incident_id` in crimes; calls and crimes `neighbourhood` not in the lookup; calls and crimes `district` not in the lookup; crimes `offence_type` not in `severity_final`. Use `LEFT JOIN ... WHERE lookup key IS NULL` for the "not in lookup" checks, with a comment explaining how that finds unmatched rows. Stack with `UNION ALL`.
- [ ] **Step 4:** In `R/analysis.R`, register the final tables before export, run the query, call `assert_checks_pass`. Run `Rscript R/analysis.R`. If a check fails on today's data, stop and report it to the owner; do not change cleaning.
- [ ] **Step 5:** Run `Rscript tests/check_pipeline.R`. Expected: `All checks passed`.
- [ ] **Step 6:** Commit: `git commit -m "Add SQL integrity checks"`.

### Task 5: Cross-check queries

**Files:**
- Create: `sql/checks/incidents_by_category_year.sql`, `sql/checks/median_response_by_priority_year.sql`, `sql/checks/rate_per_100k_2025.sql`
- Modify: `R/analysis.R`, `tests/check_pipeline.R`

**Interfaces:**
- Consumes: the final registered tables from Task 4.
- Produces: one CSV per query in `outputs/sql_checks/`, named after the `.sql` file.

- [ ] **Step 1:** Add to `tests/check_pipeline.R`: the three CSVs exist; the 2025 rows of `incidents_by_category_year.csv` sum to the R count of `year(occurrence_date) == 2025` in `data/processed/crime_incidents.csv`; `rate_per_100k_2025.csv` has one row per neighbourhood in the lookup. Run. Expected: FAIL.
- [ ] **Step 2:** Write the three queries. Year and month come from `occurrence_date` / `received_date`, with a comment on why (date columns have no time zone). Medians exclude missing `response_minutes`. The rate query uses `LEFT JOIN` from neighbourhoods so neighbourhoods with no incidents show 0. A header comment in each says it exists to verify the matching DAX measure and is not loaded into Power BI.
- [ ] **Step 3:** In `R/analysis.R`, loop over `list.files("sql/checks", "\\.sql$")`, run each and write the CSV. Then `dbDisconnect(con, shutdown = TRUE)`.
- [ ] **Step 4:** Run `Rscript R/analysis.R && Rscript tests/check_pipeline.R`. Expected: `All checks passed`.
- [ ] **Step 5:** Commit: `git commit -m "Add SQL cross-check queries"`.

### Task 6: Portfolio README

**Files:**
- Modify: `README.md`, `R/sql_helpers.R`, `R/analysis.R`, `tests/check_pipeline.R`

**Interfaces:**
- Produces: `update_readme_dq(dq_log, readme_path = "README.md") -> invisible(readme_path)`; replaces the lines between `<!-- DQ_LOG_START -->` and `<!-- DQ_LOG_END -->` with a markdown table built with base R (no new package); stops if either marker is missing.

- [ ] **Step 1:** Add to `tests/check_pipeline.R`: on a temp copy of `README.md`, run `update_readme_dq` twice and check the file is identical after both runs and the block holds `nrow(dq_log) + 2` lines (header, separator, rows); a temp file without markers errors. Run. Expected: FAIL.
- [ ] **Step 2:** Implement `update_readme_dq`; call it at the end of `R/analysis.R`.
- [ ] **Step 3:** Rewrite `README.md` for a portfolio reader, in plain language without hype: what the project is (practice scenario; data is synthetic and the project is not affiliated with or produced by the Winnipeg Police Service); pipeline diagram in text (raw CSV, R cleaning, DuckDB SQL, processed CSV, Power BI); why each tool does its part (R cleaning, SQL dedup/quality/checks, DAX metrics); how to run; data quality section with the markers; repo map including `sql/`; Power BI `DataFolder` note from the current README.
- [ ] **Step 4:** Run `Rscript R/analysis.R && Rscript tests/check_pipeline.R`. Expected: `All checks passed`, and the README table is filled in.
- [ ] **Step 5:** Commit: `git commit -m "Rewrite README for portfolio and add data quality table"`.

### Task 7: Power BI data quality page steps

**Files:**
- Modify: `powerbi/DASHBOARD_GUIDE.md`

- [ ] **Step 1:** Add a "Page 4: Data quality" section: load `data_quality_log.csv` through the existing `DataFolder` parameter as a standalone table with no relationships; a table visual of all four columns sorted by `table` then `rows_affected`; a short text box explaining what the log is; same header band and theme as the other pages.
- [ ] **Step 2:** Check `git diff --stat` shows only `powerbi/DASHBOARD_GUIDE.md`.
- [ ] **Step 3:** Commit: `git commit -m "Add data quality page steps to dashboard guide"`.
- [ ] **Step 4:** Tell the owner the Power BI page is theirs to build by hand.

## Owner decisions still open (not part of this plan)

- Whether to remove `report.html` and `Rplots.pdf` from the repo.
