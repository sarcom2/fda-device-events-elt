"""Load the frozen Parquet snapshot into a local DuckDB file.

dbt reads from the raw_openfda schema, so this little step is what stands in for
"Airbyte landed the raw data in the warehouse". It's idempotent (create or
replace), so re-running it is safe.
"""
from __future__ import annotations

import argparse

import duckdb


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="fda_events.duckdb")
    ap.add_argument(
        "--events",
        default="data/snapshots/device_events_cardio_2024.parquet",
    )
    a = ap.parse_args()

    con = duckdb.connect(a.db)
    con.execute("create schema if not exists raw_openfda")
    # now() gives a real timestamp so dbt source freshness has something to check
    # (freshness here means "when did we last ingest", which is what I want).
    con.execute(
        """
        create or replace table raw_openfda.device_events as
        select *, now() as _loaded_at
        from read_parquet(?)
        """,
        [a.events],
    )
    n = con.execute("select count(*) from raw_openfda.device_events").fetchone()[0]
    print(f"loaded {n:,} rows into raw_openfda.device_events")
    con.close()


if __name__ == "__main__":
    main()
