# Police service year-end review (practice project) - Ian Gault - November 2026
# Purpose: clean the raw extracts in R, run deduplication and data checks in
# SQL (DuckDB), and export tables for the Power BI dashboard.
#
# Sections
#   0. Setup
#   1. Import
#   2. Calls for service
#   3. Neighbourhoods
#   4. Crime incidents        (4.3 removes duplicates in SQL)
#   5. Severity weights
#   6. Data quality log       (SQL)
#   7. Integrity checks       (SQL)
#   8. Export
#   9. Data quality log       (refreshes the table in README.md)


# 0. Setup ----------------------------------------------------------------
source("R/install_packages.R")

library(tidyverse)
library(janitor)
library(DataExplorer)
library(DBI)
library(duckdb)

rm(list = ls())

# In-memory DuckDB database for the queries in sql/. R data frames are
# handed to it with duckdb_register(), and results come back as data frames.
con <- dbConnect(duckdb())

raw_dir <- "data/raw"


# 1. Import ---------------------------------------------------------------
files <- list.files(raw_dir, pattern = "\\.csv$", full.names = TRUE)

raw <- purrr::map(files, read_csv)

names(raw) <- basename(files) |>
  tools::file_path_sans_ext() |>
  janitor::make_clean_names()

raw <- purrr::map(raw, janitor::clean_names)

purrr::walk(raw, dplyr::glimpse)

list2env(raw, envir = .GlobalEnv)


# 2. Calls for service ----------------------------------------------------
# row = one call received
# key = event_id
# Look for: missing values, duplicates, mixed formats, impossible values,
# inconsistent labels.

## 2.1 Dates ----
calls_for_service_work <- calls_for_service |>
  mutate(received_datetime = parse_date_time(received_datetime,
                                             orders = c("Ymd HMS", "Ymd IMp")),
         # Raw times are local time. Assign the zone after parsing so the
         # 2 times in the skipped DST hour (2-3 AM spring forward) roll ahead
         # 1 hour instead of becoming NA.
         received_datetime = force_tz(received_datetime, "America/Winnipeg",
                                      roll_dst = "post"),
         # Date-only key for the Power BI Date table relationship
         received_date = as_date(received_datetime))

# Check: which date formats are in the raw data?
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

## 2.2 Categories ----
calls_for_service_work |>
  count(neighbourhood, sort = TRUE) |>
  arrange(n)

# Same name cleaning for every table so neighbourhoods join
clean_neighbourhood <- function(x) {
  x |>
    str_squish() |>
    str_to_title() |>
    str_replace("^Saint", "St") |>
    str_remove_all("\\.")
}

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

## 2.3 Response time ----
summary(calls_for_service_work$response_minutes)

hist(calls_for_service_work$response_minutes, breaks = 100)

# Rows that match on everything except response time
calls_for_service_work |>
  group_by(across(-response_minutes)) |>
  duplicated() |>
  sum()
# So they are unique IDs

check <- calls_for_service_work |>
  mutate(check = ifelse(response_minutes < 0, "error", "good"))

summary(check$response_minutes[check$check == "error"])

check |>
  filter(!is.na(check)) |>
  group_by(priority, check) |>
  summarize(min = min(response_minutes, na.rm = TRUE),
            med = median(response_minutes, na.rm = TRUE),
            max = max(response_minutes, na.rm = TRUE))
# The negative times have medians in line with the positive times for each
# priority, so they look like sign errors: flip the sign.

calls_for_service_work <- calls_for_service_work |>
  mutate(response_minutes = abs(response_minutes))

calls_for_service_work |>
  filter(is.na(response_minutes)) |>
  distinct(priority, disposition)
# All NAs are sensible (calls that weren't dispatched)


# 3. Neighbourhoods -------------------------------------------------------
# row = one neighbourhood, with population and centroid
# key = neighbourhood_id
glimpse(neighbourhoods)

neighbourhoods <- neighbourhoods |>
  mutate(neighbourhood = clean_neighbourhood(neighbourhood))

# Check: do the calls join to the lookup?
calls_for_service_work |>
  anti_join(neighbourhoods, by = "neighbourhood") |>
  count(neighbourhood, sort = TRUE) |>
  print()

calls_for_service_work |>
  anti_join(neighbourhoods, by = "district") |>
  count(district, sort = TRUE) |>
  print()

summary(neighbourhoods)
plot_bar(neighbourhoods)
hist(neighbourhoods$population, breaks = 15)
boxplot(neighbourhoods$population)
plot_histogram(neighbourhoods)


# 4. Crime incidents ------------------------------------------------------
# row = one version of an incident record (an incident can have several)
# key = incident_id, after keeping the latest version
glimpse(crime_incidents)

## 4.1 Categories ----
crime_incidents_work <- crime_incidents |>
  rename(centroid_lat = lat, centroid_lon = lon) |>
  mutate(neighbourhood = clean_neighbourhood(neighbourhood),
         # Blank or "Unknown" neighbourhoods: block_id starts with the
         # neighbourhood_id (N31-B015 is in N31). That matched every incident
         # with a known neighbourhood, so use it to fill these in.
         neighbourhood = if_else(
           is.na(neighbourhood) | neighbourhood == "Unknown",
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

## 4.2 Dates ----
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
    occurrence_clean = force_tz(occurrence_clean, "America/Winnipeg",
                                roll_dst = "post"),
    occurrence_flag = case_when(
      is.na(occurrence_clean) ~ "unparseable",
      !between(as_date(occurrence_clean),
               ymd("2023-01-01"), ymd("2025-12-31")) ~ "out_of_scope",
      .default = "ok"
    )
  )

# Check: rows that will be removed
crime_incidents_work |> count(occurrence_flag)

crime_incidents_work |>
  filter(occurrence_flag != "ok") |>
  select(incident_id, occurrence_datetime, occurrence_clean, occurrence_flag)

## 4.3 Duplicates (SQL) ----
# Check: how many versions does each incident have?
crime_incidents_work |>
  filter(occurrence_flag == "ok") |>
  count(incident_id) |>
  count(n, name = "incidents")

# Keep the flagged table for the data quality log (section 6)
crimes_flagged <- crime_incidents_work
duckdb_register(con, "crimes_flagged", crimes_flagged)

# sql/01_dedupe_incidents.sql drops unusable dates and keeps the latest
# version of each incident
crime_incidents_work <- dbGetQuery(con, read_file("sql/01_dedupe_incidents.sql")) |>
  as_tibble() |>
  # DuckDB hands datetimes back in UTC; show them in local time again
  mutate(occurrence_clean = with_tz(occurrence_clean, "America/Winnipeg")) |>
  # Replace the raw text column with the cleaned datetime
  # (original values stay in crime_incidents)
  select(-occurrence_flag, -occurrence_datetime) |>
  rename(occurrence_datetime = occurrence_clean) |>
  # Date-only key for the Power BI Date table relationship
  mutate(occurrence_date = as_date(occurrence_datetime),
         .after = occurrence_datetime)

range(crime_incidents_work$occurrence_datetime)

## 4.4 Check joins ----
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


# 5. Severity weights -----------------------------------------------------
summary(severity_weights)
glimpse(severity_weights)


# 6. Data quality log (SQL) -----------------------------------------------
# Raw tables: the issues are counted in the data as it arrived
# (crimes_flagged was registered in 4.3)
duckdb_register(con, "calls_raw", calls_for_service)
duckdb_register(con, "crimes_raw", crime_incidents)

# Lookups: lists of the correct neighbourhood names and offence types
# (also used by the integrity checks in section 7)
duckdb_register(con, "neighbourhoods", neighbourhoods)
duckdb_register(con, "severity_weights", severity_weights)

dq_log <- dbGetQuery(con, read_file("sql/02_data_quality_log.sql"))
dq_log


# 7. Integrity checks (SQL) -----------------------------------------------
# One row per call and incident, and every key matches its lookup.
# Stop here rather than export tables that would break the Power BI model.

# Final cleaned tables, checked against the lookups registered in section 6
duckdb_register(con, "calls", calls_for_service_work)
duckdb_register(con, "crimes", crime_incidents_work)

integrity <- dbGetQuery(con, read_file("sql/03_integrity_checks.sql"))
integrity

if (any(integrity$failures > 0)) {
  stop("Integrity checks failed:\n",
       paste(integrity$check_name[integrity$failures > 0], collapse = "\n"))
}

dbDisconnect(con, shutdown = TRUE)


# 8. Export ---------------------------------------------------------------
str(calls_for_service_work)

# Datetimes are written as local text (no "Z") so Power BI doesn't shift
# them to UTC. na = "" so Power Query reads missing values as null.
calls_for_service_work |>
  mutate(received_datetime = format(received_datetime, "%Y-%m-%d %H:%M:%S")) |>
  write_csv("data/processed/calls_for_service.csv", na = "")
crime_incidents_work |>
  mutate(occurrence_datetime = format(occurrence_datetime, "%Y-%m-%d %H:%M:%S")) |>
  write_csv("data/processed/crime_incidents.csv", na = "")
write_csv(neighbourhoods, "data/processed/neighbourhoods.csv", na = "")
write_csv(severity_weights, "data/processed/severity_weights.csv", na = "")
write_csv(dq_log, "data/processed/data_quality_log.csv", na = "")


# 9. Data Quality Log -----------------------------------------------------

# Refresh the data quality table in README.md. The table sits between two
# marker lines, and each run replaces whatever is between them.
readme <- readLines("README.md")
start  <- which(readme == "<!-- DQ_LOG_START -->")
end    <- which(readme == "<!-- DQ_LOG_END -->")

dq_table <- c(
  "| Issue | Table | Rows | Action taken |",
  "|---|---|---:|---|",
  paste("|", dq_log$issue, "|", dq_log$table, "|",
        format(dq_log$rows_affected, big.mark = ",", trim = TRUE), "|",
        dq_log$action_taken, "|")
)

writeLines(c(readme[1:start], dq_table, readme[end:length(readme)]), "README.md")

# Record package versions for reproducibility
writeLines(capture.output(sessionInfo()), "outputs/session_info.txt")
