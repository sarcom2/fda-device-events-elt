# Looker Studio mirror

The real dashboard for this project is the Evidence.dev one in [`../dashboard/`](../dashboard)
(it runs off the DuckDB mart and builds in CI). This folder is a Looker Studio
version of the same thing, since Looker Studio is the tool a lot of "business"
users actually open.

Looker Studio is hosted by Google and can't live in a git repo, so what's here
is the data behind it plus the recipe to rebuild it in a couple of minutes.

## The data

Four small CSVs, already aggregated the way the charts want them:

| File | Grain | Chart |
|---|---|---|
| `kpis.csv` | one row | three scorecards: reports, deaths, death rate |
| `by_device.csv` | one row per device type | bar: death rate by device (top 12) |
| `by_class.csv` | one row per FDA risk class | bar: reports by class |
| `by_month.csv` | one row per month | time series: death rate across 2024 |

## Building it (about 2 minutes)

1. Open [lookerstudio.google.com](https://lookerstudio.google.com), Blank Report.
2. Add data, pick **File Upload**, drop in `kpis.csv`. Repeat for the other
   three (each becomes its own data source).
3. Charts:
   - **Scorecard** x3 on `kpis`: `reports`, `deaths`, `death_rate` (format the
     last one as a percentage).
   - **Bar** on `by_device`: dimension `device_name`, metric `death_rate`, sorted
     descending.
   - **Bar** on `by_class`: dimension `device_class`, metric `reports`.
   - **Time series** on `by_month`: dimension `month`, metric `death_rate`.
4. Tidy the layout, then File, Download, and save a PNG here as `dashboard.png`.

## Screenshot

![Looker Studio dashboard](dashboard.png)

_(shows up here once you export it)_
