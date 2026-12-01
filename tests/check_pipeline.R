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

dbDisconnect(con, shutdown = TRUE)
cat("All checks passed\n")
