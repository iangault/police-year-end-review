# Test Day Cheat Sheet

Write the two date routines on scrap paper before starting.

## Dates in R: 5 steps

1. **Look:** see which formats are there.
   ```r
   df |> count(pattern = str_replace_all(datetime_col, "[0-9]", "9"))
   ```
2. **Parse:** one line, listing the formats you saw. Check the data dictionary for day-first dates and anything marked as UTC.
   ```r
   parse_date_time(datetime_col, orders = c("Ymd HMS", "dmY HM"))
   ```
   - Only list `dmY` (day first) unless the dictionary says month first.
   - If "Z" values are really local time, `str_remove(datetime_col, "Z$")` first.
   - Then `force_tz(x, "America/Winnipeg", roll_dst = "post")`.
3. **Flag and filter:** NA = couldn't parse. Also check the date is inside the scope in the dictionary. Count both for the quality log.
4. **Add a date-only column:** `as_date(datetime_col)`. This is what Power BI links on.
5. **Export:** `format(x, "%Y-%m-%d %H:%M:%S")` on datetimes, and `write_csv(..., na = "")`.

## Duplicates and versions in R

```r
sum(duplicated(df))                               # exact duplicates, for the log
df <- df |>
  distinct() |>                                   # remove exact duplicates
  arrange(id, desc(record_updated)) |>            # newest version on top
  distinct(id, .keep_all = TRUE)                  # keep newest per id
df |> count(id) |> filter(n > 1)                  # check: expect 0 rows
```

Measure each step's rows removed separately for the log.

## Dates in Power BI: 5 steps

1. **Import the CSVs.** Check date columns show as Date. (Auto date/time off is optional.)
2. **Modeling > New table**, paste:
   ```dax
   Date = ADDCOLUMNS(
       CALENDAR(DATE(2023,1,1), DATE(2025,12,31)),
       "Year", YEAR([Date]),
       "Month", FORMAT([Date], "mmm"),
       "MonthNum", MONTH([Date]))
   ```
3. **Mark it:** Table tools > Mark as date table > `Date`. Then `Month` column > Sort by column > `MonthNum`.
4. **Link it:** Model view, drag `Date[Date]` onto each fact table's date-only column.
5. **Use it:** every Year/Month slicer and axis comes from `Date`, never a fact table's date.
   ```dax
   Prior Year Count = CALCULATE([Incident Count], SAMEPERIODLASTYEAR('Date'[Date]))
   ```

## Model in one line each

- Fact tables (incidents, calls) don't connect to each other. Both connect to the dimensions.
- Dimensions: Date, neighbourhoods, severity_weights (offence type).
- Slicers come from dimension columns (`'Date'[Year]`, `neighbourhoods[district]`).
- Measures go in an empty `_Measures` table.

## If Power BI refresh breaks

- Remove `Columns = N` from the `Csv.Document` step.
- Delete the `Changed column type` step, select all, Transform > Detect data type.
- Check dates are Date, datetimes are Date/Time, lat/lon are Decimal.

## If stuck

Write down an assumption and move on. The task sheet allows it.
