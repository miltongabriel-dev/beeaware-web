#!/usr/bin/env python3
"""Monthly crime counts for the UK police forces too big for one query.

The UkPoliceAdapter edge function asks data.police.uk for each force's
crimes with a single `poly` query. That endpoint refuses (HTTP 503) any
query that would return more than about 10,000 crimes, so the eight
largest forces (Metropolitan Police, West Midlands, West Yorkshire, ...)
never get counts and stay blank on the map.

This importer splits each of those forces into boxes, splits again any
box the API refuses, merges the crimes (deduplicated by crime id), keeps
only those inside the force boundary stored in geo_areas, and writes the
monthly counts per category in exactly the shape UkPoliceAdapter writes
(same source, same source_record_id), so police_force_crime_summary
treats them like every other force.

  python3 import_uk_large_forces.py                  # latest 2 months
  python3 import_uk_large_forces.py --months 6       # latest 6 months
  python3 import_uk_large_forces.py --forces metropolitan --dry-run

Needs SUPABASE_ACCESS_TOKEN (database read/write) and shapely.
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import shapely
from shapely.geometry import box, shape
from shapely.prepared import prep

PROJECT_REF = "brjzkdtkmewbodpqjhkj"
DATES_URL = "https://data.police.uk/api/crimes-street-dates"
CRIMES_URL = "https://data.police.uk/api/crimes-street/all-crime"
USER_AGENT = "io.beeaware.app (BeeAware UK police importer)"
ADAPTER_NAME = "UkPoliceAdapter"

# data.police.uk force id -> geo_areas.name (ONS PFA23NM), as in uk_police.ts.
LARGE_FORCES = {
    "avon-and-somerset": "Avon and Somerset",
    "essex": "Essex",
    "metropolitan": "Metropolitan Police",
    "south-yorkshire": "South Yorkshire",
    "sussex": "Sussex",
    "thames-valley": "Thames Valley",
    "west-midlands": "West Midlands",
    "west-yorkshire": "West Yorkshire",
}

# Same mapping as CATEGORY_MAP in uk_police.ts.
CATEGORY_MAP = {
    "violent-crime": ("VIOLENCE", "assault", "high"),
    "robbery": ("PROPERTY", "robbery", "high"),
    "possession-of-weapons": ("PUBLIC_SAFETY", "weapon", "high"),
    "burglary": ("PROPERTY", "burglary", "medium"),
    "vehicle-crime": ("PROPERTY", "vehicle_theft", "medium"),
    "drugs": ("PUBLIC_SAFETY", "drugs", "medium"),
    "theft-from-the-person": ("PROPERTY", "theft", "medium"),
    "criminal-damage-arson": ("PUBLIC_SAFETY", "disturbance", "medium"),
    "public-order": ("PUBLIC_SAFETY", "disturbance", "low"),
    "anti-social-behaviour": ("COMMUNITY", "disorder", "low"),
    "bicycle-theft": ("PROPERTY", "theft", "low"),
    "shoplifting": ("PROPERTY", "theft", "low"),
    "other-theft": ("PROPERTY", "theft", "low"),
    "other-crime": ("COMMUNITY", "other", "low"),
}

CONCURRENCY = 4
MAX_DEPTH = 12
START_CELL_DEG = 0.15  # initial grid; the API usually accepts boxes this size outside city centres


# ---------------------------------------------------------------- database

def sql(query):
    token = os.environ.get("SUPABASE_ACCESS_TOKEN")
    if not token:
        sys.exit("SUPABASE_ACCESS_TOKEN is not set")
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{PROJECT_REF}/database/query",
        data=json.dumps({"query": query}).encode(),
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=300) as res:
        return json.loads(res.read() or b"[]")


def lit(v):
    if v is None:
        return "null"
    if isinstance(v, (int, float)):
        return repr(v)
    return "'" + str(v).replace("'", "''") + "'"


def load_boundaries(names):
    rows = sql(
        "select name, st_asgeojson(geometry, 6) as g from geo_areas "
        f"where area_type = 'POLICE_FORCE' and name in ({', '.join(lit(n) for n in names)})"
    )
    return {r["name"]: shape(json.loads(r["g"])) for r in rows}


def upsert_sql(rows):
    src = f"(select id from security_sources where adapter_name = {lit(ADAPTER_NAME)})"
    values = ",\n".join(
        "(" + ", ".join([
            "'GB'", src, lit(r["source_record_id"]), "'official'",
            f"{lit(r['event_category'])}::security_event_category", lit(r["event_type"]),
            lit(r["original_category"]), lit(r["occurred_at"]), "'DISTRICT'", "0.60",
            lit(r["district"]), str(r["occurrence_count"]), lit(r["severity"]), "0.600",
        ]) + ")"
        for r in rows
    )
    return (
        "insert into security_events (country_code, source_id, source_record_id, source_type, "
        "event_category, event_type, original_category, occurred_at, geo_precision, "
        "location_confidence, district, occurrence_count, severity, confidence_score) values\n"
        + values
        + "\non conflict (source_id, source_record_id) do update set "
        "occurrence_count = excluded.occurrence_count, event_category = excluded.event_category, "
        "event_type = excluded.event_type, severity = excluded.severity, district = excluded.district, "
        "updated_at = now();"
    )


# ---------------------------------------------------------------- data.police.uk

def http_json(url, attempts=4):
    """Return parsed JSON, or None when the API refuses the box as too big (503)."""
    for attempt in range(1, attempts + 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=120) as res:
                return json.loads(res.read())
        except urllib.error.HTTPError as e:
            if e.code == 503:
                return None
            if attempt == attempts or e.code not in (429, 500, 502, 504):
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == attempts:
                raise
        time.sleep(2 * attempt)


def latest_months(n):
    dates = sorted((d["date"] for d in http_json(DATES_URL)), reverse=True)
    return sorted(dates[:n])


def poly_param(b):
    minx, miny, maxx, maxy = b
    pts = [(miny, minx), (maxy, minx), (maxy, maxx), (miny, maxx)]
    return ":".join(f"{lat:.5f},{lng:.5f}" for lat, lng in pts)


def split(b):
    minx, miny, maxx, maxy = b
    mx, my = (minx + maxx) / 2, (miny + maxy) / 2
    return [(minx, miny, mx, my), (mx, miny, maxx, my), (minx, my, mx, maxy), (mx, my, maxx, maxy)]


def start_grid(geom):
    minx, miny, maxx, maxy = geom.bounds
    cells = []
    x = minx
    while x < maxx:
        y = miny
        while y < maxy:
            b = (x, y, min(x + START_CELL_DEG, maxx), min(y + START_CELL_DEG, maxy))
            if geom.intersects(box(*b)):
                cells.append(b)
            y += START_CELL_DEG
        x += START_CELL_DEG
    return cells


def fetch_force_month(geom, month, pool):
    """All crimes inside `geom` for `month`, keyed by crime id."""
    prepared = prep(geom)
    crimes = {}
    queue = [(b, 0) for b in start_grid(geom)]
    requests = 0

    def get(item):
        b, _ = item
        return http_json(f"{CRIMES_URL}?poly={poly_param(b)}&date={month}")

    while queue:
        results = list(pool.map(get, queue))
        requests += len(queue)
        nxt = []
        for (b, depth), res in zip(queue, results):
            if res is None:
                if depth >= MAX_DEPTH:
                    raise RuntimeError(f"box {b} still refused at depth {depth}")
                nxt += [(c, depth + 1) for c in split(b) if prepared.intersects(box(*c))]
                continue
            for c in res:
                crimes[c["id"]] = c
        queue = nxt

    inside = {}
    for cid, c in crimes.items():
        loc = c.get("location") or {}
        try:
            lng, lat = float(loc["longitude"]), float(loc["latitude"])
        except (KeyError, TypeError, ValueError):
            continue
        if prepared.contains(shapely.Point(lng, lat)):
            inside[cid] = c
    return inside, requests


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--months", type=int, default=2, help="latest N published months")
    ap.add_argument("--forces", nargs="*", default=list(LARGE_FORCES), help="data.police.uk force ids")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--boundary", help="GeoJSON geometry file to use instead of geo_areas (one force, testing)")
    args = ap.parse_args()

    unknown = [f for f in args.forces if f not in LARGE_FORCES]
    if unknown:
        sys.exit(f"unknown force ids: {unknown}")

    months = latest_months(args.months)
    if args.boundary:
        if len(args.forces) != 1:
            sys.exit("--boundary needs exactly one --forces id")
        with open(args.boundary) as fh:
            boundaries = {LARGE_FORCES[args.forces[0]]: shape(json.load(fh))}
    else:
        boundaries = load_boundaries([LARGE_FORCES[f] for f in args.forces])
    print(f"months: {', '.join(months)}")

    total_rows = 0
    with ThreadPoolExecutor(CONCURRENCY) as pool:
        for force in args.forces:
            name = LARGE_FORCES[force]
            geom = boundaries.get(name)
            if geom is None:
                print(f"{force}: no boundary in geo_areas named {name!r}, skipped")
                continue
            for month in months:
                t0 = time.time()
                crimes, nreq = fetch_force_month(geom, month, pool)
                counts = {}
                for c in crimes.values():
                    if c.get("category") in CATEGORY_MAP:
                        counts[c["category"]] = counts.get(c["category"], 0) + 1
                rows = []
                for cat, n in sorted(counts.items()):
                    ecat, etype, sev = CATEGORY_MAP[cat]
                    rows.append({
                        "source_record_id": f"uk-police-{force}-{month}-{cat}",
                        "event_category": ecat, "event_type": etype, "original_category": cat,
                        "occurred_at": f"{month}-01T00:00:00Z", "district": name,
                        "occurrence_count": n, "severity": sev,
                    })
                print(f"{force} {month}: {sum(counts.values())} crimes, {nreq} requests, "
                      f"{time.time() - t0:.0f}s")
                if rows and not args.dry_run:
                    sql(upsert_sql(rows))
                total_rows += len(rows)

    if not args.dry_run:
        sql("refresh materialized view public.mv_security_event_monthly;")
    print(f"done: {total_rows} rows{' (dry run, nothing written)' if args.dry_run else ''}")


if __name__ == "__main__":
    main()
