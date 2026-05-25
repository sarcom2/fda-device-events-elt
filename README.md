# FDA device events, an ELT pipeline (Airbyte · dbt · DuckDB / BigQuery)

> **Built:** March – May 2026

An end-to-end ELT pipeline over real **FDA medical device adverse-event data**
(the openFDA MAUDE database). It ingests reports from the API, models them into
a star schema with dbt (staging → intermediate → marts), tests the whole thing,
and hands a clean analytics table to my other project, a model that predicts
which reports ended in a patient death.

I'm a biomedical engineer, so device-safety data is the stuff I actually care
about. This started as a way to get properly comfortable with dbt and a real
warehouse workflow.

## A small confession about the "two warehouses"

I built the first version of this on a **Snowflake** trial. When the trial ran
out I didn't want to start paying, so I moved the whole thing to **DuckDB**, and because I'd been careful to keep the SQL free of Snowflake-specific tricks,
the move was almost nothing: swap the target in `profiles.yml`, re-run. That
experience is baked into how the project is written:

- **DuckDB** is what actually runs, locally and in CI, no credentials, free.
- **BigQuery** is wired up as a second target and runs if you set the env vars
  (the free sandbox is enough).
- **Snowflake** is still in `profiles.yml` too. I don't keep a paid account, so
  it isn't run in CI, but the config is real and the models would build on it
  unchanged. The one spot where the three warehouses actually disagree (date
  parsing, safe casting) sits in dispatched macros (`macros/`), which is exactly
  why the migration was painless.

So that line about swapping warehouses isn't a tagline. DuckDB is the default
because the portability turned out to be real.

## The data

- **Source:** [openFDA device event API](https://open.fda.gov/apis/device/event/) (public, no key needed for light use).
- **Slice:** Cardiovascular devices, all reports *received* in 2024.
- **Size:** ~108,265 reports, of which **1,878 are deaths (1.73%)**. That imbalance
  is the whole point downstream.
- Ingestion is idempotent and reproducible: a frozen Parquet snapshot lives in
  `data/snapshots/` so CI builds the exact same numbers every time, and
  `make extract` re-pulls fresh from the live API.

> Tiny gotcha I hit: openFDA lets you pull up to **999** rows per page without
> an API key. Ask for a round `1000` and it 403s with `API_KEY_MISSING`. Took me
> way too long to notice the round number was the problem.

## Architecture

```mermaid
flowchart LR
    A[openFDA API] -->|Airbyte / Python extract| B[(raw_openfda.device_events)]
    B --> C[stg_openfda__device_events]
    C --> D[int_device_events_enriched]
    D --> E[dim_device]
    D --> F[dim_manufacturer]
    D --> G[dim_event_type]
    D --> H[dim_date]
    D --> I[fact_adverse_event]
    E & F & G & H & I --> J[mart_device_safety]
    J --> K[Evidence dashboard]
    J --> L[risk-model project]
```

Layers:
- **staging**, one clean, typed view over the raw landing table. Parse the
  `YYYYMMDD` strings, null out openFDA's empty strings, safe-cast the numerics.
- **intermediate**, dedup to one row per report and add derived features.
- **marts**, a Kimball-style star schema (`fact_adverse_event` + four `dim_`
  tables) plus a wide, denormalised `mart_device_safety` that feeds the
  dashboard and the model.

## Dashboards

- **Evidence.dev** (`dashboard/`) is the real one: SQL + markdown over the DuckDB
  mart, builds to a static site in CI.
- **Looker Studio** (`looker-studio/`) mirrors it for people who live in Google's
  BI tool. That folder has the aggregated CSVs plus a 2-minute recipe, since
  Looker Studio is hosted and can't live in the repo itself.

## Stack

| Piece | Tool |
|---|---|
| Ingestion | Airbyte low-code source (`airbyte/`) + a Python fallback (`ingestion/`) |
| Transform | dbt (`dbt-duckdb`, `dbt-bigquery`) + `dbt_utils` |
| Warehouse | DuckDB (default) · BigQuery · Snowflake (wired) |
| Dashboard | Evidence.dev (`dashboard/`), Looker Studio mirror |
| CI | GitHub Actions, build + test on every push |

## Running it

```bash
make setup     # venv + install
make build     # load the snapshot into DuckDB, run + test every model
make docs      # generate the lineage docs (dbt docs)
make extract   # (optional) re-pull fresh data from the live openFDA API
```

`make build` needs zero credentials, it's the same thing CI runs.

To point it at BigQuery instead:

```bash
export BQ_PROJECT=your-project GOOGLE_APPLICATION_CREDENTIALS=~/key.json
dbt build --target bigquery
```

## Tests & data quality

**27 dbt tests** run on every build, `not_null` / `unique` on the keys,
`relationships` from the fact to every dimension, `accepted_values` on the
categoricals (event type, device class, patient sex), plus **source freshness**
monitoring on the raw table. Nothing ships if a test is red.

## What I'd do next (a.k.a. the honest TODO list)

- Manufacturer names are messy in openFDA (one company, a dozen spellings). I
  uppercased them as a blunt first pass; real cleanup needs fuzzy matching.
- Add the openFDA **device classification** endpoint as a second source to
  enrich `dim_device` (review panel, regulation), the freshness setup is
  already there for a second source.
- `patient_age` comes without a reliable unit, so I don't lean on it. Would be
  worth untangling.
