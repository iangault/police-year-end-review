# Power BI Dashboard Guide

Planning notes for the Part B analysis page and the Part C dashboard. Layout ideas come from the structure of a published police annual statistical report (text only; colours and exact layout not reviewed).

## What to take from the reference report

- **Each number has two comparisons.** Most figures appear as the 2025 value with "% vs 2024" and "% vs 3 Year average" underneath. The task sheet asks for both comparisons (B1), so use this on the KPI cards.
- **A repeating table layout:** Crime Type | 2025 | 2024 | % Change (2024) | % Change (3 Year) | Clearance %. Easy to rebuild as a matrix.
- **Small trend panels:** several small line or column charts, each titled like "Violent Crimes: 2020 - 2025", with the % change written on the chart.
- **District pages:** % change by crime category, a crime density map, and the crime type table.
- **Plain header band:** section name on the left, report name and page number on the right.

Copy the structure, not the branding. Leave out the crest, logo and report name. This is synthetic data, and the dashboard should not look like an official police product.

One difference: the reference report's titles describe the chart ("Traffic Stops: 2019 - 2025"). The task asks for **takeaway titles** ("Violent incidents fell 5% in 2025"), so use takeaway titles.

## Pages

Two dashboard pages for the Executive, plus a third "Analysis" page holding the Part B tables. Keeping them separate keeps the dashboard pages clean.

### Page 1: Crime overview (2023 to 2025)

**Slicers** (row under the header):
- Year (dropdown or tiles)
- Offence Category (button tiles: Violent / Property / Other)
- District (dropdown)

Build Year from `'Date'[Year]` and District from `neighbourhoods[district]`. Both are shared tables, so sync them to the other pages (View > Sync slicers).

**KPI cards** (top row, 4 cards, report style with a big number and a comparison line under it):

| Card | Value | Line under it |
|---|---|---|
| Total Incidents | `[Incident Count]` | `+x% vs 2024 · +y% vs 3-yr avg` |
| YoY % | `[YoY %]` | prior-year count |
| Violent Severity Index | `[Violent Severity Index]` | % change vs prior year |
| Violent Clearance Rate | `[Violent Clearance Rate]` | prior-year rate |

**Visuals:**
1. **Monthly trend line by offence category** (required). Line chart with Month on the x-axis and 3 lines.
2. **Rate per 100k by neighbourhood** (required). There are only centroids, not boundary shapes, so a filled map won't work. Use a **bubble map** (Map or Azure Map) at the neighbourhood centroid, coloured by rate. As a backup, add a **ranked bar chart** of the top 15 neighbourhoods by rate. That works without a map and also supports B2.
3. **% change by offence type** (like page 9 of the reference report): horizontal bars, one series vs 2024 and one vs the 3-year average.
4. **Report-style table**: Offence Type | 2025 | 2024 | % Chg | % Chg 3-yr | Clearance %.

### Page 2: Calls for service

**Slicers:** Year and District (synced from page 1), Priority, and Call Type if there's room.

**KPI cards:** Total Calls, Dispatched Share, Median Response (P1), Mental Health Calls Referred since the pilot.

**Visuals:**
1. **Monthly call volume and dispatched share** (required): "Line and clustered column" chart, columns for volume and a line for dispatched % on the second axis.
2. **Median response time by priority and year** (required): clustered column chart (Priority on the axis, Year as the legend) or a matrix with a heat-style background.
3. **Mental Health calls, dispatched vs referred** (required): stacked column chart by month. Mark 2025-06-01 with a text box and line, or an x-axis constant line if your version allows it on a date axis.
4. **Notes on the chart:** a small text note that "Wellness Check" is a new call type from 2025-03-01, so its jump isn't read as a real increase (B5c).

### Page 3: Analysis (Part B)

- **B1:** matrix by year with Count, % change, Severity Index (all and Violent).
- **B2:** table of neighbourhood, count, population, rate, CI low and CI high, sorted by rate. Add a scatter of rate vs count so small neighbourhoods with unstable rates stand out.
- **B3:** cumulative curve, blocks ranked on the x-axis and cumulative % of incidents on the y-axis. Cards for "top 5% of blocks = x% of incidents" and "y% of blocks = 50% of incidents".
- **B4:** month × year matrix with conditional-format shading for seasonality, plus cards for Q4 2025 vs Q4 2024 and vs the Q4 3-year average.
- **B5b:** Mental Health dispatched calls for June to December in each year, side by side.

### Page 4: Data quality

Shows the data quality log from the R/SQL pipeline, so a reader can see what was found in the raw data and how it was handled.

**Load the table**

1. Home > Transform data. In Power Query, duplicate one of the existing CSV queries (right-click > Duplicate) so it reuses the `DataFolder` parameter.
2. In the duplicate, change the file name in the Source step to `data_quality_log.csv`. Rename the query `data_quality_log`.
3. Check the column types: `issue`, `table`, `action_taken` as Text and `rows_affected` as Whole Number. Close & Apply.
4. In Model view, leave it unconnected. It is a standalone reference table, so it needs no relationships, and slicers on other pages won't filter it.

**Build the page**

1. Add a page named "Data quality" and copy the header band from another page.
2. Add a **table visual** with all four columns. Sort by `table`, then by `rows_affected` descending. Rename the headers to "Issue", "Table", "Rows affected" and "Action taken". Format `rows_affected` with a thousands separator.
3. Optional: add a data bar to `rows_affected` (conditional formatting > Data bars) in the theme's main colour, so the larger issues stand out.
4. Add a short text box above the table, for example: "Problems found in the raw extracts, how many rows each affected, and what the cleaning did. Counts are recalculated each time the pipeline runs."
5. Don't sync the Year, Offence Category or District slicers to this page.

**After a pipeline run:** refresh the report (Home > Refresh) to pick up the new counts. The 2026-12-01 change also filled in 141 incident neighbourhoods from `block_id`, so neighbourhood rates on pages 1 and 3 shift slightly after the refresh.

## How to build it

### 1. Model (do this first)

**Date table** (required by the task sheet)

1. Optional: File > Options > Auto date/time off. Skip it if time is short.
2. Modeling > New table, paste:
   ```dax
   Date = ADDCOLUMNS(
       CALENDAR(DATE(2023,1,1), DATE(2025,12,31)),
       "Year", YEAR([Date]),
       "Month", FORMAT([Date], "mmm"),
       "MonthNum", MONTH([Date]))
   ```
3. Select the table, then Table tools > Mark as date table > choose `Date`.
4. Select the `Month` column, then Sort by column > `MonthNum`.
5. In Model view, drag `Date[Date]` onto `crime_incidents[occurrence_date]` and onto `calls_for_service[received_date]`. These date-only columns come from the R exports. A datetime column won't match the Date table's keys.
6. Use `'Date'[Year]` and `'Date'[Month]` for every slicer and axis, never a fact table's date column.
7. Prior year:
   ```dax
   Prior Year Count = CALCULATE([Incident Count], SAMEPERIODLASTYEAR('Date'[Date]))
   ```

**Relationships**

- The two fact tables have no shared key and don't connect to each other. They connect through the shared dimensions (Date, neighbourhoods), which is how one slicer filters both.
- Build the District slicer from `neighbourhoods[district]`, not from the `district` column in a fact table.
- Relationships, all one-to-many and single direction:
  - Date → incidents and Date → calls
  - neighbourhoods → incidents and neighbourhoods → calls
  - severity_weights → incidents (on `offence_type`)
- Put all measures in an empty `_Measures` table, and set a format for each one (%, 0.0, #,0).

### 2. Theme and colours

- View > Themes > Customize current theme, then save it as JSON so it can be reused.
- Dark navy for the header band and titles, mid grey for secondary text, white background.
- For the 3 offence categories, use a colour-blind-safe set such as blue `#0072B2`, orange `#E69F00` and grey `#7F7F7F`. Keep each category's colour the same on every visual.
- For % change, don't use red/green. Use one colour for up and another for down (orange/blue), and put the sign in the label.

### 3. Layout

- Canvas 16:9 (1280 × 720). Turn on View > Gridlines and Snap to grid.
- Header band about 60 px tall: page title on the left, "Data as of 2026-01-05" on the right.
- Order: slicers, then cards, then the two main visuals, then supporting visuals. Same margins everywhere (around 16 px); line items up with Format > Align.
- Font Segoe UI. Card values about 28 pt, titles 12 to 14 pt, axis labels 9 to 10 pt.
- Remove what isn't needed: most gridlines, visual borders, and data labels on dense charts.

### 4. Takeaway titles

Make titles dynamic with a measure: Format > Title > fx.

```dax
Title Trend =
"Violent incidents " &
IF([YoY %] < 0, "down ", "up ") & FORMAT(ABS([YoY %]), "0%") &
" vs " & (SELECTEDVALUE('Date'[Year]) - 1)
```

The title then changes with the slicers. For example, the map title can say "Rate per 100k, 2025" when 2025 is selected.

### 5. Slicer behaviour (every visual must respond)

- Test each slicer against every visual.
- `Violent Severity Index` uses `CALCULATE(..., offence_category = "Violent")`, which overrides the Offence Category slicer. If someone selects "Property", the card would still show the Violent number. Wrap the filter in `KEEPFILTERS(...)` so the card goes blank instead. Either way, mention the choice in "About this data".

### 6. "About this data" text box

Small, bottom corner of page 1. Cover:
- Synthetic RMS/CAD extract, pulled 2026-01-05.
- One row per incident: latest version kept, duplicates removed.
- 6 incidents excluded for unusable or out-of-range dates.
- Timestamps marked "Z" were treated as local time.
- 141 incidents had no coordinates. They are included in counts but not on maps.
- City population is the sum of neighbourhood populations, held constant across years.
- Severity Index = sum of weights ÷ population × 100,000 ÷ 1,000.

### 7. Final checks

- Every visual responds to slicers, and month names sort in calendar order, not alphabetically.
- Card totals match the R row counts.
- Check colours with a colour-blind simulator or a greyscale screenshot.
- Hover tooltips show the values with useful formatting.
