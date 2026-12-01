# WPS Data Scientist Assessment - Ian Gault - November 9, 2026
# Purpose: clean data, analyze it, export for Power BI visualizations


# Setup -------------------------------------------------------------------
source("R/install_packages.R")

library(tidyverse)
library(janitor)
library(DataExplorer)
library(DBI)
library(duckdb)

rm(list = ls())

# SQL helpers, and an in-memory DuckDB database for the queries in sql/
source("R/sql_helpers.R")
con <- dbConnect(duckdb())

raw_dir <- "data/raw"

# 1. Import ---------------------------------------------------------------
files <- list.files(raw_dir, pattern = "\\.csv$", full.names = TRUE)

raw  <- purrr::map(files, read_csv)

names(raw) <- basename(files) |> 
  tools::file_path_sans_ext() |> 
  janitor::make_clean_names()

raw <- purrr::map(raw, janitor::clean_names)

# Number each raw row so a cleaned row can be matched back to its raw
# version in SQL (data quality log). Dropped before export.
raw <- purrr::map(raw, \(df) mutate(df, row_id = row_number(), .before = 1))

purrr::walk(raw, dplyr::glimpse)

list2env(raw, envir = .GlobalEnv)


# 2a. EDA -----------------------------------------------------------------

# calls_for_service ----
# row = call received
# key = event_id 
# to do's
# missing values, duplicates, mixe formats, impossible values, inconsistent labels.
# datetiime, check NAs, check categories for errors, maybe factors for plotting,
# Questions: distribution of calls per date, proportions of call types, or priority
# or disposition, or matching with dispatched, maybe respond minutes by category
# map with the events per neighborhood or district

## date -----
calls_for_service_work <- calls_for_service |> 
  mutate(received_datetime = parse_date_time(received_datetime,
                                             orders = c("Ymd HMS", "Ymd IMp")),
         # Raw times are Winnipeg local. Assign the zone after parsing so the
         # 2 times in the skipped DST hour (2-3 AM spring forward) roll ahead
         # 1 hour instead of becoming NA.
         # dst_shifted records which rows that applied to (data quality log).
         dst_shifted = !is.na(received_datetime) &
           is.na(force_tz(received_datetime, "America/Winnipeg", roll_dst = c("NA", "post"))),
         received_datetime = force_tz(received_datetime, "America/Winnipeg",
                                      roll_dst = "post"),
         # Date-only key for the Power BI Date table relationship
         received_date = as_date(received_datetime))


### Check for dates -----

calls_for_service |> 
  mutate(pattern = str_replace_all(received_datetime, "[0-9]", "9")) |> 
  count(pattern, sort = TRUE)

calls_for_service$received_datetime[is.na(calls_for_service_work$received_datetime)] |> 
  head(20)

calls_for_service_work |> 
  count(received_date) |>
  ggplot(aes(received_date, n)) +
  geom_line()

sum(is.na(calls_for_service_work$received_datetime))
range(calls_for_service_work$received_datetime)

plot_bar(calls_for_service_work)

## categories ----
# plot_missing(calls_for_service)
calls_for_service_work |>
  count(neighbourhood, sort = TRUE) |> 
  arrange(n)
# slice min?

clean_neighbourhood <- function(x) {
  x |> 
    str_squish() |> 
    str_to_title() |> 
    str_replace("^Saint", "St") |> 
    str_remove_all("\\.")
}

#Apply same function to each DF so in line
calls_for_service_work <- calls_for_service_work |> 
  mutate(neighbourhood = clean_neighbourhood(neighbourhood),
         call_type = str_squish(str_to_title(call_type)),
         priority = factor(as.numeric(str_remove(priority, "P")), levels = 1:5),
         dispatched = case_when(
           dispatched %in% c("1", "Y") ~ TRUE,
           dispatched %in% c("0", "N") ~ FALSE
         ))

unique(calls_for_service_work$dispatched)
unique(calls_for_service_work$priority)


# Response Time

summary(calls_for_service_work$response_minutes)

hist(calls_for_service_work$response_minutes, breaks = 100)

names(calls_for_service_work)

calls_for_service_work |>
  select(-row_id) |> 
  group_by(across(-response_minutes)) |> 
  duplicated() |> 
  sum()
# So they are unique IDs

check <- calls_for_service_work |> 
  mutate(check = ifelse(response_minutes < 0, "error", "good"))
  
summary(check$response_minutes[check$response_minutes == "error"])  

check |> 
  filter(!is.na(check)) |> 
  group_by(priority, check) |> 
  summarize(min = min(response_minutes, na.rm = TRUE),
            med = median(response_minutes, na.rm = TRUE),
            max = max(response_minutes, na.rm = TRUE))
# the neg time median are in line with pos time medians based on priority
# rationale for flipping the sign

calls_for_service_work <- calls_for_service_work |> 
  mutate(response_minutes = abs(response_minutes))

calls_for_service_work |>
  filter(is.na(response_minutes)) |> 
  distinct(priority, disposition)
# All NAs are sensible

# Neigbourhod ----
# DataExplorer::create_report(neighbourhoods)
glimpse(neighbourhoods)
# row = neighbourhood pop and location
# key = neigbiurhood id

neighbourhoods <- neighbourhoods |> 
  mutate(neighbourhood = clean_neighbourhood(neighbourhood))

calls_for_service_work |> 
  anti_join(neighbourhoods, by = "neighbourhood") |> 
  count(neighbourhood, sort = TRUE) |> 
  print()

plot_bar(neighbourhoods)

calls_for_service_work |> 
  anti_join(neighbourhoods, by = "district") |> 
  count(district, sort = TRUE) |> 
  print()

summary(neighbourhoods)

hist(neighbourhoods$population, breaks = 15)
boxplot(neighbourhoods$population)

plot_histogram(neighbourhoods)

# Crime_incident ----

glimpse(crime_incidents)

# row = 
# key = incident_id

crime_incidents_work <- crime_incidents |> 
  rename(centroid_lat = lat, centroid_lon = lon) |> 
  mutate(neighbourhood = clean_neighbourhood(neighbourhood),
         # Some incidents have a blank or "Unknown" neighbourhood. The
         # block_id starts with the neighbourhood_id (N31-B015 is in N31),
         # which matched on every incident with a known neighbourhood, so
         # use it to fill these in. Coordinates stay blank: they are
         # incident locations and can't be recovered.
         neighbourhood_recovered = is.na(neighbourhood) | neighbourhood == "Unknown",
         neighbourhood = if_else(
           neighbourhood_recovered,
           neighbourhoods$neighbourhood[match(str_extract(block_id, "^N\\d+"),
                                              neighbourhoods$neighbourhood_id)],
           neighbourhood
         ),
         cleared = case_when(
           cleared %in% c("N", "No") | is.na(cleared) ~ FALSE,
           cleared %in% c("Y", "Yes") ~ TRUE
         ),
         offence_type = str_squish(offence_type),
         offence_type = case_when(
           offence_type %in% c("B&E", "Break & Enter")     ~ "Break and Enter",
           offence_type == "Shop lifting"                  ~ "Shoplifting",
           offence_type == "Theft From Vehicle"            ~ "Theft from Vehicle",
           offence_type %in% c("ASSAULT LEVEL 1", "Assualt - Level 1",
                               "assault - level 1")        ~ "Assault - Level 1",
           .default = offence_type
         )) 
### Dates -----

# Raw formats: "Ymd HMS", "Ymd HMS" with T/Z, and day-first "dmY HM"
crime_incidents |>
  mutate(pattern = str_replace_all(occurrence_datetime, "[0-9]", "9")) |>
  count(pattern, sort = TRUE)

crime_incidents_work <- crime_incidents_work |>
  mutate(
    occurrence_clean = parse_date_time(
      str_remove(occurrence_datetime, "Z$"),   # Z values are local time, so drop the Z
      orders = c("Ymd HMS", "dmY HM")          # day-first only, no mdY
    ),
    dst_shifted = !is.na(occurrence_clean) &
      is.na(force_tz(occurrence_clean, "America/Winnipeg", roll_dst = c("NA", "post"))),
    occurrence_clean = force_tz(occurrence_clean, "America/Winnipeg",
                                roll_dst = "post"),
    occurrence_flag = case_when(
      is.na(occurrence_clean) ~ "unparseable",
      !between(as_date(occurrence_clean),
               ymd("2023-01-01"), ymd("2025-12-31")) ~ "out_of_scope",
      .default = "ok"
    )
  )

# Audit: rows that will be removed
crime_incidents_work |> count(occurrence_flag)

crime_incidents_work |>
  filter(occurrence_flag != "ok") |>
  select(incident_id, occurrence_datetime, occurrence_clean, occurrence_flag)

# Keep the flagged table (before filtering) for the SQL steps
crimes_flagged <- crime_incidents_work
duckdb_register(con, "crimes_flagged", crimes_flagged)

# Keep usable rows; replace the raw text column with the cleaned datetime
# (original values stay in crime_incidents)
crime_incidents_work <- crime_incidents_work |>
  filter(occurrence_flag == "ok") |>
  select(-occurrence_flag, -occurrence_datetime) |>
  rename(occurrence_datetime = occurrence_clean) |>
  # Date-only key for the Power BI Date table relationship
  mutate(occurrence_date = as_date(occurrence_datetime),
         .after = occurrence_datetime)

range(crime_incidents_work$occurrence_datetime)

# Report updated

crime_incidents_work |> 
  group_by(incident_id) |> 
  count(record_updated, sort = TRUE) |> 
  pull(n) |> 
  table() 

# Keep the latest version of each incident. The rule lives in SQL
# (see sql/01_dedupe_incidents.sql); it returns the row_ids to keep.
keep_rows <- run_sql(con, "sql/01_dedupe_incidents.sql")$row_id

crime_incidents_work <- crime_incidents_work |> 
  filter(row_id %in% keep_rows) |> 
  arrange(incident_id)

# Categories

crime_incidents_work |> 
  anti_join(neighbourhoods, by = "district") |> 
  count(district, sort = TRUE) |> 
  print()

crime_incidents_work |> 
  anti_join(neighbourhoods, by = "neighbourhood") |> 
  count(neighbourhood, sort = TRUE) |> 
  print()

plot_bar(crime_incidents_work)


glimpse(crime_incidents_work)

# Severity ----

summary(severity_weights)
glimpse(severity_weights)

# 2b. Data quality log (SQL) ---------------------------------------------
# Register the raw and cleaned tables with DuckDB, then count each issue
# in SQL (see sql/02_data_quality_log.sql).
duckdb_register(con, "calls_raw", raw$calls_for_service)
duckdb_register(con, "crimes_raw", raw$crime_incidents)
duckdb_register(con, "neighbourhoods_raw", raw$neighbourhoods)
duckdb_register(con, "calls_clean", calls_for_service_work)
duckdb_register(con, "neighbourhoods_clean", neighbourhoods)

dq_log <- run_sql(con, "sql/02_data_quality_log.sql")
print(dq_log)

# 2c. Integrity checks (SQL) ---------------------------------------------
# Stop before export if any ID repeats or any key fails to match its
# lookup table (see sql/03_integrity_checks.sql).
duckdb_register(con, "calls_final", calls_for_service_work)
duckdb_register(con, "crimes_final", crime_incidents_work)
duckdb_register(con, "neighbourhoods_final", neighbourhoods)
duckdb_register(con, "severity_final", severity_weights)

integrity <- run_sql(con, "sql/03_integrity_checks.sql")
print(integrity)
assert_checks_pass(integrity)

# 2d. Cross-checks (SQL) -------------------------------------------------
# Values Power BI also calculates, written out so the DAX results can be
# checked against an independent calculation. Not loaded into Power BI.
dir.create("outputs/sql_checks", showWarnings = FALSE)
for (f in list.files("sql/checks", pattern = "\\.sql$", full.names = TRUE)) {
  out <- file.path("outputs/sql_checks",
                   paste0(tools::file_path_sans_ext(basename(f)), ".csv"))
  write_csv(run_sql(con, f), out, na = "")
}

dbDisconnect(con, shutdown = TRUE)

# 3. Export ---------------------------------------------------------------
str(calls_for_service_work)

# Datetimes cleaned in section 2; here they are only written as local text
# (no "Z") so Power BI doesn't shift them to UTC.
# na = "" so Power Query reads missing values as null, not the text "NA".
calls_for_service_work |>
  select(-row_id, -dst_shifted) |>
  mutate(received_datetime = format(received_datetime, "%Y-%m-%d %H:%M:%S")) |>
  write_csv("data/processed/calls_for_service.csv", na = "")
crime_incidents_work |>
  select(-row_id, -dst_shifted, -neighbourhood_recovered) |>
  mutate(occurrence_datetime = format(occurrence_datetime, "%Y-%m-%d %H:%M:%S")) |>
  write_csv("data/processed/crime_incidents.csv", na = "")
neighbourhoods |>
  select(-row_id) |>
  write_csv("data/processed/neighbourhoods.csv", na = "")
severity_weights |>
  select(-row_id) |>
  write_csv("data/processed/severity_weights.csv", na = "")
write_csv(dq_log, "data/processed/data_quality_log.csv", na = "")

# Refresh the data quality table in README.md
update_readme_dq(dq_log, "README.md")

# 4. Reproducibility ------------------------------------------------------

writeLines(capture.output(sessionInfo()), "outputs/session_info.txt")

