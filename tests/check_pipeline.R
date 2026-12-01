# Pipeline checks. Run from the project root after the pipeline:
#   Rscript R/analysis.R
#   Rscript tests/check_pipeline.R
# Each check stops with an error if it fails.

suppressMessages({
  library(tidyverse)
  library(DBI)
  library(duckdb)
})
source("R/sql_helpers.R")

con <- dbConnect(duckdb())

# run_sql() runs a .sql file and returns the result as a data frame
tmp_sql <- tempfile(fileext = ".sql")
writeLines("SELECT 42 AS x", tmp_sql)
stopifnot(run_sql(con, tmp_sql)$x == 42)

# The four processed CSVs must match the committed versions, so the
# Power BI file keeps working
stopifnot(system("git diff --quiet data/processed/") == 0)

# Task 2: incidents deduplicated in SQL
stopifnot(file.exists("sql/01_dedupe_incidents.sql"))
ci <- read_csv("data/processed/crime_incidents.csv", show_col_types = FALSE)
stopifnot(!anyDuplicated(ci$incident_id))
stopifnot(!"row_id" %in% names(ci))

# Task 3: data quality log built in SQL
dq <- read_csv("data/processed/data_quality_log.csv", show_col_types = FALSE)
stopifnot(identical(names(dq), c("issue", "table", "rows_affected", "action_taken")))
stopifnot(all(dq$rows_affected >= 0))

# Recount three issues straight from the raw files, separately from the SQL
raw_calls  <- read_csv("data/raw/calls_for_service.csv", show_col_types = FALSE)
raw_crimes <- read_csv("data/raw/crime_incidents.csv", show_col_types = FALSE)
dq_count <- function(pattern) {
  hit <- dq$rows_affected[str_detect(dq$issue, regex(pattern, ignore_case = TRUE))]
  stopifnot(length(hit) == 1)  # exactly one log row matches
  hit
}
stopifnot(dq_count("negative response") == sum(raw_calls$response_minutes < 0, na.rm = TRUE))
stopifnot(dq_count("exact duplicate") == nrow(raw_crimes) - nrow(distinct(raw_crimes)))
stopifnot(dq_count("cleared.*blank") == sum(is.na(raw_crimes$cleared)))

# Spring-forward hour: 2:00-2:59 AM on the DST start dates. The repeated
# fall-back hour is a valid time and must not be counted.
dst_start <- as_date(c("2023-03-12", "2024-03-10", "2025-03-09"))
raw_received <- parse_date_time(raw_calls$received_datetime,
                                orders = c("Ymd HMS", "Ymd IMp"), quiet = TRUE)
stopifnot(dq_count("received.*spring-forward") ==
            sum(as_date(raw_received) %in% dst_start & hour(raw_received) == 2, na.rm = TRUE))

# Task 4 (owner decision A): missing or "Unknown" incident neighbourhoods
# are recovered from the block_id prefix, and the log reports how many
raw_missing_hood <- is.na(raw_crimes$neighbourhood) |
  str_to_title(str_squish(raw_crimes$neighbourhood)) == "Unknown"
stopifnot(dq_count("neighbourhood missing") == sum(raw_missing_hood))
hoods <- read_csv("data/processed/neighbourhoods.csv", show_col_types = FALSE)
stopifnot(all(ci$neighbourhood %in% hoods$neighbourhood))

# Task 4: assert_checks_pass() passes clean results and names failures
stopifnot(isTRUE(assert_checks_pass(data.frame(check_name = "a", failures = 0L))))
stopifnot(tryCatch(
  assert_checks_pass(data.frame(check_name = "dup_ids", failures = 2L)),
  error = function(e) grepl("dup_ids", conditionMessage(e))
))

# Task 5: cross-check outputs, for comparing with the DAX measures
chk_dir <- "outputs/sql_checks"
stopifnot(file.exists(file.path(chk_dir, c("incidents_by_category_year.csv",
                                           "median_response_by_priority_year.csv",
                                           "rate_per_100k_2025.csv"))))
by_cat <- read_csv(file.path(chk_dir, "incidents_by_category_year.csv"), show_col_types = FALSE)
stopifnot(sum(by_cat$incidents[by_cat$year == 2025]) == sum(year(ci$occurrence_date) == 2025))
rates <- read_csv(file.path(chk_dir, "rate_per_100k_2025.csv"), show_col_types = FALSE)
stopifnot(nrow(rates) == nrow(hoods))

# Task 6: update_readme_dq() fills the table between the markers, and
# running it twice gives the same file
tmp_md <- tempfile(fileext = ".md")
writeLines(c("# Title", "<!-- DQ_LOG_START -->", "old", "<!-- DQ_LOG_END -->", "end"), tmp_md)
update_readme_dq(dq, tmp_md)
first <- readLines(tmp_md)
update_readme_dq(dq, tmp_md)
stopifnot(identical(first, readLines(tmp_md)))
block <- first[(which(first == "<!-- DQ_LOG_START -->") + 1):(which(first == "<!-- DQ_LOG_END -->") - 1)]
stopifnot(length(block) == nrow(dq) + 2)  # header, separator, one line per issue
stopifnot(first[1] == "# Title", tail(first, 1) == "end")

no_markers <- tempfile(fileext = ".md")
writeLines("# No markers here", no_markers)
stopifnot(tryCatch({ update_readme_dq(dq, no_markers); FALSE }, error = function(e) TRUE))

# The real README carries the current log
readme <- readLines("README.md")
stopifnot(all(vapply(dq$issue, \(i) any(startsWith(readme, paste0("| ", i, " |"))), logical(1))))

# Final review fixes
readme_txt <- paste(readme, collapse = "\n")
# The Power BI page is built by hand; the README must not say it exists yet
stopifnot(!grepl("appears on a page of the Power BI report", readme_txt, fixed = TRUE))
stopifnot(grepl("DASHBOARD_GUIDE.md", readme_txt, fixed = TRUE))
# No overstated claims; correct minimum R version (\(x) lambdas need 4.1)
stopifnot(!grepl("line by line", readme_txt, fixed = TRUE))
stopifnot(grepl("R 4.1 or later", readme_txt, fixed = TRUE))
# The regexp comment sits directly above the WHERE line it explains
dq_sql <- readLines("sql/02_data_quality_log.sql")
comment_at <- grep("regexp_full_match is TRUE", dq_sql, fixed = TRUE)
where_at   <- grep("WHERE NOT regexp_full_match", dq_sql, fixed = TRUE)[1]
stopifnot(length(comment_at) == 1, (where_at - comment_at) %in% 1:3)

dbDisconnect(con, shutdown = TRUE)
cat("All checks passed\n")
