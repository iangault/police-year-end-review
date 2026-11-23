packages <- c("tidyverse", "janitor", "DataExplorer", "stringr")

missing <- setdiff(packages, rownames(installed.packages()))

if (length(missing)) install.packages(missing)

