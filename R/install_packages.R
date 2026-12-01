packages <- c("tidyverse", "janitor", "DataExplorer", "stringr", "duckdb", "DBI")

missing <- setdiff(packages, rownames(installed.packages()))

if (length(missing)) install.packages(missing, repos = "https://cloud.r-project.org")

