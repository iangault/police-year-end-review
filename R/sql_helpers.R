# Helpers for running the SQL files in sql/ against DuckDB.

# Read a .sql file and run it on a DuckDB connection.
# Returns the query result as a data frame.
run_sql <- function(con, path) {
  query <- readr::read_file(path)
  DBI::dbGetQuery(con, query)
}
