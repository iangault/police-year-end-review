---
title: "Practice Assessment: Data Scientist, Police Service"
subtitle: "Mock 4-hour technical test, R/RStudio and Power BI"
---

> **Practice material.** The police service, neighbourhoods, people and numbers in this exercise are fictional and synthetic. The format imitates a municipal police data science assessment and is not a copy of any real test.

# Instructions

- **Time:** 4 hours, all parts included. Start a timer and stop when it goes off.
- **Tools:** R/RStudio (any packages) and Power BI Desktop. Package documentation is allowed. AI assistants are not; practise under the stricter rule.
- **Submit:**
  1. One commented R script or Quarto file that runs from top to bottom
  2. Your cleaned CSV export(s)
  3. A `.pbix` file
  4. A one-page briefing note (Word or PDF)
- Read `DATA_DICTIONARY.md` before you start. It is part of the test.
- If something is ambiguous, state an assumption and carry on.

# Scenario

It is the first week of January 2026. The Senior Data Scientist has asked you to prepare the **2025 year-end crime and calls-for-service review** for the Executive. The Records Management System (RMS) and Computer-Aided Dispatch (CAD) extracts were pulled on **2026-01-05**. The Executive will make two decisions from your work:

1. which neighbourhoods to prioritise for a 2026 place-based problem-solving initiative, and
2. whether the **Mental Health Diversion pilot**, launched **2025-06-01** (eligible mental-health calls routed to a crisis line instead of a patrol unit), should be expanded.

# Files

| File | Description |
|---|---|
| `crime_incidents.csv` | RMS incident extract, occurrences 2023–2025 |
| `calls_for_service.csv` | CAD event extract, 2023–2025 |
| `neighbourhoods.csv` | Neighbourhood lookup with population and centroid coordinates |
| `severity_weights.csv` | Offence-type severity weights |
| `DATA_DICTIONARY.md` | Field definitions and extract notes |

# Part A: Data preparation in R (about 75 minutes, 20 points)

**A1.** Load all four files. Clean and standardise them so that each incident and each call appears **once**, with valid dates and categories that join correctly to the lookup tables.

**A2.** Produce a **data-quality log**: a table with columns `issue`, `table`, `rows_affected` and `action_taken`. Include it in your script output and summarise it briefly in your briefing note.

**A3.** Export analysis-ready tables for Power BI. Keep incidents and calls at **one row per event**, with the fields you need, plus any lookup tables.

# Part B: Analysis in Power BI (about 60 minutes, 25 points)

R is used for data preparation only (Part A). Answer the questions below in Power BI from the Part A exports, using the data model and DAX measures. Do not pre-aggregate or pre-calculate results in R. Put the supporting tables and visuals on an **analysis page** (separate from the two dashboard pages in Part C), and carry the answers into the briefing note.

**B1. Year-end summary.** For 2023–2025, report incident counts by `offence_category` and in total. Report the % change in 2025 vs 2024, and in 2025 vs the 2023–2024 average. Compute a **Severity Index** for each year as

  `Severity Index = Σ(severity_weight) ÷ city population × 100,000 ÷ 1,000`

for all incidents and for Violent incidents only, and report the 2025 % change. Use the sum of `neighbourhoods.csv` population as the city population, and assume it is constant across years. In two or three sentences, explain why counts and severity can move differently.

**B2. Neighbourhood priorities.** Compute 2025 incident rates per 100,000 residents by neighbourhood, with 95% confidence intervals. Recommend **three** neighbourhoods for the 2026 initiative and justify the choice. Rank by more than the rate alone.

**B3. Concentration.** Using `block_id` (a micro-place unit), what share of 2025 incidents occurred in the top 5% of blocks that had at least one incident? What % of those blocks account for 50% of incidents? What does this imply for the initiative?

**B4. Seasonality and recent trend.** Describe the monthly seasonality of Violent incidents. A manager has said that "crime fell sharply in Q4 2025." Assess whether the data support that claim.

**B5. Calls for service.**

  (a) Report median response time by priority for 2023–2025, after handling invalid values. Describe the trend.

  (b) Estimate the effect of the Mental Health Diversion pilot on **dispatched** Mental Health calls. Compare June–December 2025 with the same months in 2023 and 2024, so that seasonality is accounted for, and check whether the pre-pilot trend explains part of the change. Report the difference and state the limits of this comparison.

  (c) Flag any other call-type changes in 2025 that the Executive should not misread.

# Part C: Power BI dashboard (about 75 minutes, 30 points)

Build a **two-page** dashboard from your Part A exports, in the same `.pbix` as the Part B analysis page.

**Page 1: Crime overview (2023–2025)**

- KPI cards for Total Incidents, YoY % vs prior year, Violent Severity Index and Violent Clearance Rate
- A monthly trend line by offence category
- A map or filled visual of 2025 rate per 100k by neighbourhood
- Slicers for Year, Offence Category and District, with every visual responding to them

**Page 2: Calls for service**

- Monthly call volume and dispatched share
- Median response time by priority and year
- A visual showing Mental Health calls, dispatched vs referred, before and after 2025-06-01

**Required:**

- A date table marked as a date table
- **DAX measures, not calculated columns or values precomputed in R**, for:
  - Incident count
  - Prior-year count
  - YoY %
  - Rate per 100k
  - Severity Index
  - Clearance rate
  - Median response time
- A star-schema model: incident and call fact tables, with dimensions for date, neighbourhood and offence type

**Design:**

- Readable layout
- Chart titles that state the takeaway, not just the metric
- An accessible palette that does not rely on red/green
- A short "About this data" text box

# Part D: Briefing note (about 30 minutes, 15 points)

Write **one page** to the Superintendent, Strategic Services, covering:

- three key findings
- the neighbourhood recommendation
- the diversion pilot recommendation
- two data caveats a non-technical reader must know

Use plain language and no code.

# Scoring (100 points)

| Area | Points | What earns full marks |
|---|---|---|
| Data preparation and quality log | 20 | All major quality issues found and handled transparently |
| Analysis correctness and reasoning | 25 | Correct numbers from Power BI measures, appropriate methods, assumptions stated |
| Dashboard function | 20 | Measures in DAX, working model and slicers, date intelligence |
| Dashboard design | 10 | Clear hierarchy, takeaway titles, accessible colours |
| Briefing note | 15 | Decision-ready, caveats explained plainly |
| Reproducibility and code quality | 10 | Script runs end to end, commented, no manual edits to data |
