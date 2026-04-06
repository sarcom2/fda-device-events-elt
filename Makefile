# Handy targets. DuckDB is the default target everywhere, so `make build` needs
# zero credentials. Point dbt at the repo-local profiles.yml with --profiles-dir.
VENV := .venv/bin
DB := fda_events.duckdb
SNAPSHOT := data/snapshots/device_events_cardio_2024.parquet
DBT := $(VENV)/dbt --profiles-dir .

.PHONY: setup extract load deps build test docs clean all

setup:
	python3 -m venv .venv
	$(VENV)/pip install -q -r requirements.txt

extract:  ## pull a fresh slice straight from the live openFDA API
	$(VENV)/python ingestion/extract_openfda.py --out $(SNAPSHOT)

load:  ## load the frozen snapshot into DuckDB (stands in for Airbyte landing the data)
	$(VENV)/python ingestion/load_snapshot.py --db $(DB) --events $(SNAPSHOT)

deps:
	$(VENV)/dbt deps

build: load  ## the whole pipeline on DuckDB: load -> run models -> test
	$(DBT) build

test:
	$(DBT) test

docs:  ## generate the lineage docs
	$(DBT) docs generate

all: setup deps build

clean:
	rm -f $(DB) $(DB).wal
	rm -rf target dbt_packages logs
