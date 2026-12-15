#!/usr/bin/env python3
"""SSP-SP per-occurrence map pins -> security_events.

SSP-SP publishes one row per boletim de ocorrência, with coordinates on
~80% of rows, in SPDadosCriminais_{year}.xlsx (156 MB / ~910k rows for
2026 by November). That is far beyond what the ingest-security-sources
Edge Function can parse (see supabase/functions/_shared/adapters/br/
sp_ssp.ts), so this runs outside Supabase: here, or monthly from
.github/workflows/sp-ssp-points.yml.

What it writes (one source, "SSP-SP - Dados Criminais (ocorrências)"):
  - only the last --days days (default 100): the map shows pins from the
    last 90 days, and the 12-month retention job removes older rows anyway;
  - only rows with real coordinates inside São Paulo state;
  - privacy: coordinates rounded to 3 decimals (~110 m, the block, not the
    door), date only (no time), no street address; sexual-violence
    records are skipped entirely (SSP-SP already blanks their addresses);
  - district = the DP name exactly as in geo_areas, so the
    resolve_security_event_geo_area trigger links each pin to its DP
    polygon and the choropleth counts it.

The older SSP-SP district aggregates (source "SSP-SP - Dados Criminais",
Jan-Jun 2026) are left untouched; these points start where they stop.

Database access goes through the Supabase Management API SQL endpoint,
so the only credential is a personal access token in
SUPABASE_ACCESS_TOKEN.

Usage:
  python3 import_sp_points.py --dry-run          # parse + counts, no writes
  python3 import_sp_points.py                    # import the last 100 days
  python3 import_sp_points.py --xlsx file.xlsx   # use a downloaded file
"""
import argparse
import collections
import datetime as dt
import json
import os
import re
import sys
import tempfile
import unicodedata
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

PROJECT_REF = os.environ.get("SUPABASE_PROJECT_REF", "brjzkdtkmewbodpqjhkj")
FILE_URL = "https://www.ssp.sp.gov.br/assets/estatistica/transparencia/spDados/SPDadosCriminais_{year}.xlsx"
SOURCE = {
    "name": "SSP-SP - Dados Criminais (ocorrências)",
    "organisation": "Secretaria da Segurança Pública do Estado de São Paulo",
    "source_url": "https://www.ssp.sp.gov.br/estatistica/consultas",
    "adapter_name": "SpSspPointsImporter",
    "adapter_version": "1.0.0",
}
NS = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
EXCEL_EPOCH = dt.date(1899, 12, 30)

# Same closed set and mapping as sp_ssp.ts's NATUREZA_MAP (accent-stripped
# upper -> category, event_type, severity), minus sexual violence, which is
# never turned into a pin.
NATUREZA_MAP = {
    "FURTO - OUTROS": ("PROPERTY", "theft", "low"),
    "FURTO DE VEICULO": ("PROPERTY", "vehicle_theft", "low"),
    "FURTO DE CARGA": ("PROPERTY", "theft", "low"),
    "ROUBO - OUTROS": ("PROPERTY", "robbery", "medium"),
    "ROUBO DE VEICULO": ("PROPERTY", "vehicle_robbery", "medium"),
    "ROUBO DE CARGA": ("PROPERTY", "cargo_robbery", "medium"),
    "LESAO CORPORAL DOLOSA": ("VIOLENCE", "assault", "medium"),
    "LESAO CORPORAL CULPOSA POR ACIDENTE DE TRANSITO": ("ROAD_SAFETY", "accident", "low"),
    "LESAO CORPORAL CULPOSA - OUTRAS": ("VIOLENCE", "assault", "low"),
    "LESAO CORPORAL SEGUIDA DE MORTE": ("VIOLENCE", "homicide", "high"),
    "TRAFICO DE ENTORPECENTES": ("PUBLIC_SAFETY", "drugs", "medium"),
    "PORTE DE ENTORPECENTES": ("PUBLIC_SAFETY", "drugs", "low"),
    "APREENSAO DE ENTORPECENTES": ("PUBLIC_SAFETY", "drugs", "low"),
    "PORTE DE ARMA": ("PUBLIC_SAFETY", "weapon", "medium"),
    "TENTATIVA DE HOMICIDIO": ("VIOLENCE", "attempted_homicide", "medium"),
    "HOMICIDIO DOLOSO": ("VIOLENCE", "homicide", "high"),
    "HOMICIDIO CULPOSO POR ACIDENTE DE TRANSITO": ("ROAD_SAFETY", "fatal_accident", "high"),
    "HOMICIDIO CULPOSO OUTROS": ("VIOLENCE", "homicide", "high"),
    "HOMICIDIO DOLOSO POR ACIDENTE DE TRANSITO": ("VIOLENCE", "homicide", "high"),
    "EXTORSAO MEDIANTE SEQUESTRO": ("VIOLENCE", "kidnapping", "high"),
    "LATROCINIO": ("VIOLENCE", "homicide", "high"),
}
SKIPPED_NATUREZAS = {"ESTUPRO", "ESTUPRO DE VULNERAVEL"}


def strip_accents(s):
    s = unicodedata.normalize("NFKD", s or "")
    return "".join(c for c in s if not unicodedata.combining(c)).upper().strip()


# ---------------------------------------------------------------- database

def sql(query):
    """Runs SQL through the Supabase Management API and returns the rows."""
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


def ensure_source():
    rows = sql(f"select id from security_sources where adapter_name = {lit(SOURCE['adapter_name'])}")
    if rows:
        return rows[0]["id"]
    cols = ", ".join(SOURCE)
    vals = ", ".join(lit(v) for v in SOURCE.values())
    rows = sql(
        f"insert into security_sources (country_code, state_code, source_type, refresh_frequency, geo_precision, {cols}) "
        f"values ('BR', 'SP', 'official', 'monthly', 'STREET', {vals}) returning id"
    )
    return rows[0]["id"]


def load_lookups():
    dps = sql("select name from geo_areas where area_type = 'DP'")
    munis = sql("select city_ibge_code, name from geo_areas where area_type = 'MUNICIPALITY' and state_code = 'SP'")
    return ({strip_accents(r["name"]): r["name"] for r in dps},
            {r["city_ibge_code"]: r["name"] for r in munis})


# ---------------------------------------------------------------- xlsx

def iter_sheet_rows(xlsx_path):
    """Yields dicts (header -> value) for every data sheet, streaming the XML."""
    z = zipfile.ZipFile(xlsx_path)
    shared = []
    for _, el in ET.iterparse(z.open("xl/sharedStrings.xml")):
        if el.tag == NS + "si":
            shared.append("".join(t.text or "" for t in el.iter(NS + "t")))
            el.clear()
    wb = z.read("xl/workbook.xml").decode()
    rels = dict(re.findall(r'Id="(rId\d+)"[^>]*Target="([^"]+)"', z.read("xl/_rels/workbook.xml.rels").decode()))
    col_re = re.compile(r"[A-Z]+")
    for name, rid in re.findall(r'<sheet name="([^"]+)"[^>]*r:id="(rId\d+)"', wb):
        if not re.search(r"\d{4}", name):  # skips "Campos da Tabela_SPDADOS"
            continue
        header = None
        for _, el in ET.iterparse(z.open("xl/" + rels[rid].lstrip("/").removeprefix("xl/"))):
            if el.tag != NS + "row":
                continue
            row = {}
            for c in el.findall(NS + "c"):
                v = c.find(NS + "v")
                x = v.text if v is not None else ""
                if c.get("t") == "s" and x:
                    x = shared[int(x)]
                row[col_re.match(c.get("r")).group(0)] = x
            el.clear()
            if header is None:
                header = row
                continue
            yield {header[k]: v for k, v in row.items() if k in header}


def to_event(r, since, dp_names, muni_names):
    natureza = strip_accents(r.get("NATUREZA_APURADA"))
    if natureza in SKIPPED_NATUREZAS:
        return None, "sexual_violence"
    mapped = NATUREZA_MAP.get(natureza)
    if not mapped:
        return None, "unmapped"
    try:
        lat, lon = float(r.get("LATITUDE") or 0), float(r.get("LONGITUDE") or 0)
    except ValueError:
        return None, "no_coords"
    if not (-25.4 < lat < -19.7 and -53.2 < lon < -44.1):  # São Paulo state bbox
        return None, "no_coords"
    try:
        day = EXCEL_EPOCH + dt.timedelta(days=int(float(r.get("DATA_OCORRENCIA_BO") or 0)))
    except ValueError:
        return None, "no_date"
    if day < since or day > dt.date.today():
        return None, "out_of_window"
    category, event_type, severity = mapped
    ibge = (r.get("COD IBGE") or "").split(".")[0] or None
    dp_raw = r.get("NOME_DELEGACIA_CIRCUNSCRICAO") or ""
    key = "|".join([r.get("ANO_BO", ""), r.get("NUM_BO", ""), r.get("NOME_DELEGACIA", ""), natureza])
    return {
        "source_record_id": key,
        "city_ibge_code": ibge,
        "event_category": category,
        "event_type": event_type,
        "original_category": (r.get("NATUREZA_APURADA") or "").strip() or None,
        "occurred_at": f"{day.isoformat()}T12:00:00-03:00",
        "lat": round(lat, 3),
        "lon": round(lon, 3),
        "neighborhood": (r.get("BAIRRO") or "").strip() or None,
        "district": dp_names.get(strip_accents(dp_raw), dp_raw.strip() or None),
        "city": muni_names.get(ibge) or (r.get("NOME_MUNICIPIO_CIRCUNSCRICAO") or "").strip() or None,
        "severity": severity,
    }, "ok"


def upsert(source_id, events):
    values = ",\n".join(
        "(" + ", ".join([
            "'BR'", "'SP'", lit(e["city_ibge_code"]), lit(source_id), lit(e["source_record_id"]), "'official'",
            lit(e["event_category"]) + "::security_event_category", lit(e["event_type"]), lit(e["original_category"]),
            lit(e["occurred_at"]), f"st_setsrid(st_makepoint({e['lon']}, {e['lat']}), 4326)",
            "'STREET'::geo_precision", lit(e["neighborhood"]), lit(e["district"]), lit(e["city"]), "'SP'",
            str(e["count"]), lit(e["severity"]),
        ]) + ")"
        for e in events
    )
    sql(
        "insert into security_events (country_code, state_code, city_ibge_code, source_id, source_record_id, "
        "source_type, event_category, event_type, original_category, occurred_at, location, geo_precision, "
        "neighborhood, district, city, state, occurrence_count, severity) values\n" + values +
        "\non conflict (source_id, source_record_id) do update set "
        "event_category = excluded.event_category, event_type = excluded.event_type, "
        "original_category = excluded.original_category, occurred_at = excluded.occurred_at, "
        "location = excluded.location, neighborhood = excluded.neighborhood, district = excluded.district, "
        "city = excluded.city, occurrence_count = excluded.occurrence_count, severity = excluded.severity"
    )


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--xlsx", help="local SPDadosCriminais_{year}.xlsx (downloaded if omitted)")
    ap.add_argument("--days", type=int, default=100)
    ap.add_argument("--batch", type=int, default=1000)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    since = dt.date.today() - dt.timedelta(days=args.days)
    path = args.xlsx
    if not path:
        path = os.path.join(tempfile.mkdtemp(), "sp.xlsx")
        print("downloading", FILE_URL.format(year=dt.date.today().year), flush=True)
        urllib.request.urlretrieve(FILE_URL.format(year=dt.date.today().year), path)

    dp_names, muni_names = load_lookups()
    print(f"lookups: {len(dp_names)} DPs, {len(muni_names)} municipalities", flush=True)

    # One BO can list the same natureza on several rows (several victims or
    # objects): one pin per BO + natureza, with occurrence_count = rows.
    events, reasons = {}, collections.Counter()
    for r in iter_sheet_rows(path):
        ev, why = to_event(r, since, dp_names, muni_names)
        reasons[why] += 1
        if ev:
            prev = events.get(ev["source_record_id"])
            ev["count"] = (prev["count"] + 1) if prev else 1
            events[ev["source_record_id"]] = ev
    rows = list(events.values())
    days = sorted(e["occurred_at"][:10] for e in rows)
    print("rows by outcome:", dict(reasons), flush=True)
    print(f"events: {len(rows)} ({days[0] if days else '-'} .. {days[-1] if days else '-'}), "
          f"linked to a DP name: {sum(e['district'] in dp_names.values() for e in rows)}", flush=True)
    if args.dry_run:
        print("sample:", json.dumps(rows[:2], ensure_ascii=False))
        return

    if not rows:
        print("nothing in the window, nothing to upsert")
        return

    source_id = ensure_source()
    for i in range(0, len(rows), args.batch):
        upsert(source_id, rows[i:i + args.batch])
        print(f"upserted {min(i + args.batch, len(rows))}/{len(rows)}", flush=True)
    sql(f"update security_sources set last_success = now(), last_check = now(), last_data_date = {lit(days[-1])} "
        f"where id = {lit(source_id)}")
    print("done")


if __name__ == "__main__":
    main()
