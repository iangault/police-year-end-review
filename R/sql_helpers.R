# Helpers for running the SQL files in sql/ against DuckDB.

# Read a .sql file and run it on a DuckDB connection.
# Returns the query result as a data frame.
run_sql <- function(con, path) {
  query <- readr::read_file(path)
  DBI::dbGetQuery(con, query)
}

# Stop the pipeline if any integrity check found problems.
# `results` has one row per check: check_name and failures (row count).
# Returns TRUE (invisibly) when every check has zero failures.
assert_checks_pass <- function(results) {
  failed <- results[results$failures > 0, ]
  if (nrow(failed) > 0) {
    stop("Integrity checks failed: ",
         paste0(failed$check_name, " (", failed$failures, " rows)", collapse = ", "),
         call. = FALSE)
  }
  invisible(TRUE)
}
