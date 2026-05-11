"""
Pull medical device adverse event reports from the openFDA API.

This is the reproducible / backup path for the ingestion. The "real" ingest in
this project is an Airbyte low-code source (see airbyte/source_openfda.yaml),
but Airbyte needs a running instance and I didn't want CI to depend on that, so
this script pulls the same data with plain Python and drops a frozen Parquet
snapshot that the dbt models build on. Same rows either way.

openFDA docs: https://open.fda.gov/apis/device/event/
No API key needed for light use (it's rate limited, so be nice to it).
"""
from __future__ import annotations

import argparse
import datetime as dt
import sys
import time
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq
import requests

API = "https://api.fda.gov/device/event.json"
# openFDA lets you pull up to 999 rows per page without an API key. Ask for 1000
# and it 403s with API_KEY_MISSING - took me an embarrassingly long time to spot
# that the round number was the problem, not my query.
PAGE = 999
# openFDA won't let you skip past 25k rows on a single search, so whatever
# window I pull has to stay under that. Learned this the annoying way after a
# run just stopped returning rows around skip=25000.
MAX_SKIP = 25000


def _join(items) -> str:
    """openFDA list fields sometimes carry None entries mixed in with the real
    values, so join only the strings - a stray null shouldn't kill the whole run.
    (Didn't hit this until I pulled a full year of data. Of course.)"""
    return "|".join(str(x) for x in (items or []) if x is not None)


def flatten(rec: dict) -> dict:
    """Turn one giant nested MDR record into a flat row I can actually use.

    A raw record carries contact addresses, phone numbers, the whole mdr_text
    narrative... I don't need most of it. I keep the primary device (device[0])
    and first patient. mdr_text is left out on purpose: the narrative often
    literally says "the patient expired", which would leak the label straight
    into the model later on.
    """
    dev = (rec.get("device") or [{}])[0]
    of = dev.get("openfda") or {}
    pat = (rec.get("patient") or [{}])[0]
    return {
        "report_number": rec.get("report_number"),
        "mdr_report_key": rec.get("mdr_report_key"),
        "event_type": rec.get("event_type"),
        "date_received": rec.get("date_received"),
        "date_of_event": rec.get("date_of_event"),
        "report_source_code": rec.get("report_source_code"),
        "reporter_occupation_code": rec.get("reporter_occupation_code"),
        "source_type": _join(rec.get("source_type")),
        "product_problems": _join(rec.get("product_problems")),
        "remedial_action": _join(rec.get("remedial_action")),
        "number_devices_in_event": rec.get("number_devices_in_event"),
        "number_patients_in_event": rec.get("number_patients_in_event"),
        # device (the primary / first one listed on the report)
        "brand_name": dev.get("brand_name"),
        "generic_name": dev.get("generic_name"),
        "manufacturer_name": dev.get("manufacturer_d_name"),
        "device_report_product_code": dev.get("device_report_product_code"),
        "device_operator": dev.get("device_operator"),
        "implant_flag": dev.get("implant_flag"),
        "device_age_text": dev.get("device_age_text"),
        "device_class": of.get("device_class"),
        "device_name": of.get("device_name"),
        "medical_specialty": of.get("medical_specialty_description"),
        "regulation_number": of.get("regulation_number"),
        # patient (first one on the report)
        "patient_sex": pat.get("patient_sex"),
        "patient_age": pat.get("patient_age"),
        "patient_problems": _join(pat.get("patient_problems")),
    }


# openFDA throttles hard if you burst it - it answers 403/429 and sometimes
# just drops the connection. Without an API key you get 240 req/min, so I space
# the pages out and back off politely when it complains instead of giving up.
RETRY_STATUS = {403, 429, 500, 502, 503, 504}


def _get(params: dict, tries: int = 6) -> requests.Response:
    for attempt in range(tries):
        try:
            r = requests.get(API, params=params, timeout=60)
        except requests.RequestException as exc:  # dropped connection, timeout...
            wait = 8 * (attempt + 1)
            print(f"  request error ({exc.__class__.__name__}), waiting {wait}s", file=sys.stderr)
            time.sleep(wait)
            continue
        if r.status_code in RETRY_STATUS:
            wait = 8 * (attempt + 1)
            print(f"  HTTP {r.status_code} from openFDA, backing off {wait}s", file=sys.stderr)
            time.sleep(wait)
            continue
        return r
    raise RuntimeError("openFDA kept refusing after several retries - try again in a minute")


def pull(specialty: str, start: str, end: str) -> list[dict]:
    search = (
        f"device.openfda.medical_specialty_description:{specialty}"
        f" AND date_received:[{start} TO {end}]"
    )
    rows: list[dict] = []
    skip = 0
    while skip < MAX_SKIP:
        r = _get({"search": search, "limit": PAGE, "skip": skip})
        # openFDA answers 404 once you page past the last result - that's just
        # how you find out you're done, not a real error.
        if r.status_code == 404:
            break
        r.raise_for_status()
        results = r.json().get("results", [])
        if not results:
            break
        rows.extend(flatten(x) for x in results)
        skip += PAGE
        print(f"  ...{len(rows)} rows so far", file=sys.stderr)
        time.sleep(1.5)  # be gentle - 240 req/min without an API key
    return rows


def _month_windows(start: str, end: str):
    """Split [start, end] into one (start, end) pair per calendar month.

    openFDA caps skip at 25k rows per search, and a single specialty stays well
    under that in a month, so pulling a whole year means walking it month by
    month instead of slamming into the cap.
    """
    s = dt.datetime.strptime(start, "%Y%m%d").date()
    e = dt.datetime.strptime(end, "%Y%m%d").date()
    cur = s.replace(day=1)
    while cur <= e:
        nxt = (cur.replace(year=cur.year + 1, month=1)
               if cur.month == 12 else cur.replace(month=cur.month + 1))
        yield max(cur, s).strftime("%Y%m%d"), min(nxt - dt.timedelta(days=1), e).strftime("%Y%m%d")
        cur = nxt


def main() -> None:
    ap = argparse.ArgumentParser(description="Pull openFDA device events to Parquet")
    ap.add_argument("--specialty", default="Cardiovascular")
    ap.add_argument("--start", default="20240101", help="YYYYMMDD")
    ap.add_argument("--end", default="20241231", help="YYYYMMDD")
    ap.add_argument(
        "--out",
        default="data/snapshots/device_events_cardio_2024.parquet",
    )
    a = ap.parse_args()

    print(f"pulling {a.specialty} events {a.start}..{a.end}", file=sys.stderr)
    rows: list[dict] = []
    for m_start, m_end in _month_windows(a.start, a.end):
        print(f"  month {m_start}..{m_end}", file=sys.stderr)
        rows.extend(pull(a.specialty, m_start, m_end))
    if not rows:
        sys.exit("no rows came back - check the specialty spelling or the date window")

    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    pq.write_table(pa.Table.from_pylist(rows), out)

    deaths = sum(r["event_type"] == "Death" for r in rows)
    print(
        f"wrote {len(rows):,} rows -> {out}  "
        f"({deaths} deaths, {100 * deaths / len(rows):.2f}%)"
    )


def _selfcheck() -> None:
    # small sanity check on flatten() so a careless refactor fails loudly
    sample = {
        "report_number": "X1",
        "event_type": "Death",
        "device": [{"brand_name": "PACEMAKER", "openfda": {"device_class": "3"}}],
        "patient": [{"patient_sex": "F", "patient_problems": ["Death"]}],
        "source_type": ["Manufacturer report", "User facility"],
    }
    f = flatten(sample)
    assert f["brand_name"] == "PACEMAKER" and f["device_class"] == "3"
    assert f["patient_sex"] == "F"
    assert f["source_type"] == "Manufacturer report|User facility"
    assert _join(["a", None, "b"]) == "a|b"  # None entries get skipped, not joined
    assert "mdr_text" not in f  # narrative stays out on purpose (leakage)

    wins = list(_month_windows("20240101", "20240315"))
    assert wins[0] == ("20240101", "20240131")
    assert wins[-1] == ("20240301", "20240315") and len(wins) == 3
    print("selfcheck ok")


if __name__ == "__main__":
    if "--selfcheck" in sys.argv:
        _selfcheck()
    else:
        main()
