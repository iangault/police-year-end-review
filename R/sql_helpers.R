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

# Write the data quality log into README.md as a markdown table, replacing
# whatever sits between the two marker lines. Running it again replaces the
# table rather than adding a second one.
update_readme_dq <- function(dq_log, readme_path = "README.md") {
  start_marker <- "<!-- DQ_LOG_START -->"
  end_marker   <- "<!-- DQ_LOG_END -->"
  lines <- readLines(readme_path)
  start <- which(lines == start_marker)
  end   <- which(lines == end_marker)
  if (length(start) != 1 || length(end) != 1 || end < start) {
    stop("README needs one ", start_marker, " line followed by one ",
         end_marker, " line", call. = FALSE)
  }
  table_lines <- c(
    "| Issue | Table | Rows affected | Action taken |",
    "|---|---|---:|---|",
    paste0("| ", dq_log$issue, " | ", dq_log$table, " | ",
           format(dq_log$rows_affected, big.mark = ",", trim = TRUE), " | ",
           dq_log$action_taken, " |")
  )
  writeLines(c(lines[seq_len(start)], table_lines, lines[end:length(lines)]),
             readme_path)
  invisible(readme_path)
}
