# WPS Data Scientist Assessment - Ian Gault - November 9, 2026
# Purpose: clean data, analyze it, export for Power BI visualizations


# Setup -------------------------------------------------------------------
source("R/install_packages.R")

library(tidyverse)
library(janitor)
library(DataExplorer)

rm(list = ls())

raw_dir <- "data/raw"

# 1. Import ---------------------------------------------------------------
files <- list.files(raw_dir, pattern = "\\.csv$", full.names = TRUE)

raw  <- purrr::map(files, read_csv)

names(raw) <- basename(files) |> 
  tools::file_path_sans_ext() |> 
  janitor::make_clean_names()

raw <- purrr::map(raw, janitor::clean_names)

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
         received_datetime = force_tz(received_datetime, "America/Winnipeg",
                                      roll_dst = "post"),
         date_processed = as_date(received_datetime))

calls_for_service |> 
  mutate(pattern = str_replace_all(received_datetime, "[0-9]", "9")) |> 
  count(pattern, sort = TRUE)

calls_for_service$received_datetime[is.na(calls_for_service_work$received_datetime)] |> 
  head(20)

calls_for_service_work |> 
  count(date_processed) |> 
  ggplot(aes(date_processed, n)) + 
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
  select(-occurrence_datetime, -record_updated) |> 
  rename(centroid_lat = lat, centroid_lon = lon) |> 
  mutate(neighbourhood = clean_neighbourhood(neighbourhood),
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

# 3. Export ---------------------------------------------------------------
str(calls_for_service_work)

# Write datetime as local text (no "Z") so Power BI doesn't shift it to UTC
calls_for_service_work |>
  mutate(received_datetime = format(received_datetime, "%Y-%m-%d %H:%M:%S")) |>
  write_csv("data/processed/calls_for_service.csv")
write_csv(crime_incidents_work, "data/processed/crime_incidents.csv")
write_csv(neighbourhoods, "data/processed/neighbourhoods.csv")
write_csv(severity_weights, "data/processed/severity_weights.csv")

# 4. Reproducibility ------------------------------------------------------

writeLines(capture.output(sessionInfo()), "outputs/session_info.txt")

