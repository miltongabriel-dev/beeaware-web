"""Imports SESP-PR's violent-deaths report (municipality x month) into
security_events, for Paraná's coloured municipality areas.

Source: the "Relatório de Mortes" PDF that SESP-PR/CAPE links from
https://www.seguranca.pr.gov.br/CAPE/Estatisticas (the 2025 edition, Jan-Dec,
was published in March 2026). Its TABELA01 lists, for every one of Paraná's
399 municipalities, the monthly number of victims of four kinds of violent
death: homicídio doloso, latrocínio, lesão corporal com resultado morte and
feminicídio, then one yearly total per kind.

The PDF is turned into text with pdftotext (poppler-utils); each row is
checked against its own yearly totals and skipped if the months don't add
up. Rows are written per (municipality, month, kind) with MUNICIPALITY
precision, idempotently (re-running only updates counts).

Replaces PrSespAdapter (Edge Function), whose 30 MB quarterly PDF never fit
the function's memory and whose AISP regions have no map polygons.

Usage:
  python3 import_pr_mortes.py                 # find the newest report, import it
  python3 import_pr_mortes.py --pdf file.pdf  # use a local copy
  python3 import_pr_mortes.py --dry-run       # parse and report, write nothing
  python3 import_pr_mortes.py --sql-out f.sql # write the upsert SQL to a file

Needs SUPABASE_ACCESS_TOKEN (a Supabase personal access token with database
write access) unless --dry-run or --sql-out is given.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
import urllib.request

PROJECT_REF = os.environ.get("SUPABASE_PROJECT_REF", "brjzkdtkmewbodpqjhkj")
PAGE_URL = "https://www.seguranca.pr.gov.br/CAPE/Estatisticas"
USER_AGENT = "io.beeaware.app (BeeAware PR deaths importer)"
SOURCE = {
    "name": "SESP-PR - Relatório de Mortes Violentas (municípios)",
    "organisation": "Secretaria de Estado da Segurança Pública do Paraná (CAPE)",
    "source_url": PAGE_URL,
    "adapter_name": "PrSespMortesImporter",
    "adapter_version": "1.0.0",
}

# Column blocks of TABELA01, in order -> (original_category, event_type).
KINDS = [
    ("HOMICIDIO DOLOSO", "homicide"),
    ("LATROCINIO", "homicide"),
    ("LESAO CORPORAL COM RESULTADO MORTE", "homicide"),
    ("FEMINICIDIO", "femicide"),
]
MONTHS = ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]
MONTH_NAMES = {"JANEIRO": 1, "FEVEREIRO": 2, "MARCO": 3, "ABRIL": 4, "MAIO": 5, "JUNHO": 6, "JULHO": 7,
               "AGOSTO": 8, "SETEMBRO": 9, "OUTUBRO": 10, "NOVEMBRO": 11, "DEZEMBRO": 12}


def norm(s):
    s = unicodedata.normalize("NFKD", s or "")
    s = "".join(c for c in s if not unicodedata.combining(c)).upper()
    s = re.sub(r"[^A-Z0-9 ]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    # IBGE writes "Pérola d'Oeste", the report "PEROLA DO OESTE".
    return re.sub(r"\bDO? OESTE\b", "DOESTE", s)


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


def source_sql():
    cols = ", ".join(SOURCE)
    vals = ", ".join(lit(v) for v in SOURCE.values())
    return (
        f"insert into security_sources (country_code, state_code, source_type, refresh_frequency, geo_precision, {cols}) "
        f"select 'BR', 'PR', 'official', 'monthly', 'MUNICIPALITY', {vals} "
        f"where not exists (select 1 from security_sources where adapter_name = {lit(SOURCE['adapter_name'])});"
    )


def events_sql(events):
    src = f"(select id from security_sources where adapter_name = {lit(SOURCE['adapter_name'])})"
    values = ",\n".join(
        "(" + ", ".join([
            "'BR'", "'PR'", lit(e["city_ibge_code"]), src, lit(e["source_record_id"]), "'official'",
            "'VIOLENCE'::security_event_category", lit(e["event_type"]), lit(e["original_category"]),
            lit(e["occurred_at"]), "'MUNICIPALITY'::geo_precision", "0.50", lit(e["city"]), "'PR'",
            str(e["count"]), "'high'", "0.500",
        ]) + ")"
        for e in events
    )
    return (
        "insert into security_events (country_code, state_code, city_ibge_code, source_id, source_record_id, "
        "source_type, event_category, event_type, original_category, occurred_at, geo_precision, "
        "location_confidence, city, state, occurrence_count, severity, confidence_score) values\n" + values +
        "\non conflict (source_id, source_record_id) do update set "
        "event_type = excluded.event_type, original_category = excluded.original_category, "
        "occurred_at = excluded.occurred_at, city = excluded.city, occurrence_count = excluded.occurrence_count;"
    )


def finish_sql(last_day):
    return (
        f"update security_sources set last_success = now(), last_check = now(), last_data_date = {lit(last_day)} "
        f"where adapter_name = {lit(SOURCE['adapter_name'])};"
    )


# ---------------------------------------------------------------- source

def http_get(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=300) as res:
        return res.read()


def find_report_url():
    """Newest 'relatorio_mortes...' PDF linked from the statistics page
    (newest = latest documento/YYYY-MM upload folder)."""
    html = http_get(PAGE_URL).decode("utf-8", "replace")
    links = set(re.findall(r'href="(https?://[^"]*/documento/(\d{4}-\d{2})/[^"]*relatorio_mortes[^"]*\.pdf)"', html, re.I))
    if not links:
        sys.exit(f"no relatorio_mortes PDF linked from {PAGE_URL}")
    return max(links, key=lambda t: (t[1], t[0]))[0]


def pdf_text(path):
    return subprocess.run(["pdftotext", "-layout", path, "-"], check=True,
                          capture_output=True, text=True).stdout


def parse(text, ibge_by_name):
    """Returns (events, report) from TABELA01's rows."""
    head = re.search(r"TABELA\s*0?1\..*?PARAN[AÁ]\s+(\w+)\s+A\s+(\w+)\s+DE\s+(\d{4})", text, re.I)
    if not head:
        sys.exit("TABELA01 heading (period) not found")
    first, last, year = MONTH_NAMES.get(norm(head.group(1))), MONTH_NAMES.get(norm(head.group(2))), int(head.group(3))
    if not first or not last or last < first:
        sys.exit(f"could not read the period from: {head.group(0)!r}")
    n = last - first + 1
    tail_len = 4 * n + 4  # four blocks of n months, then one total per block

    # TABELA01 runs until TABELA02 (Curitiba by neighbourhood).
    start = head.start()
    end = text.find("TABELA02", start)
    body = text[start:end if end > 0 else len(text)]

    agg, report = {}, {"rows": 0, "bad_totals": [], "unmatched": [], "period": f"{year}-{first:02d}..{year}-{last:02d}"}
    seen = set()
    for line in body.splitlines():
        m = re.match(r"^\s*\d+\s*AISP\s+(.+?)\s+((?:\d+\s+){%d}\d+)\s*$" % (tail_len - 1), line)
        if not m:
            continue
        name, nums = m.group(1).strip(), [int(x) for x in m.group(2).split()]
        key = norm(name)
        if key in seen:
            continue
        seen.add(key)
        report["rows"] += 1
        blocks, totals = [nums[i * n:(i + 1) * n] for i in range(4)], nums[4 * n:]
        if any(sum(b) != t for b, t in zip(blocks, totals)):
            report["bad_totals"].append(name)
            continue
        ibge = ibge_by_name.get(key)
        if not ibge:
            report["unmatched"].append(name)
            continue
        for (orig, etype), block in zip(KINDS, blocks):
            for i, count in enumerate(block):
                if count <= 0:
                    continue
                month = first + i
                k = (ibge, month, etype)
                e = agg.setdefault(k, {
                    "city_ibge_code": ibge, "city": name.title(), "event_type": etype,
                    "occurred_at": f"{year}-{month:02d}-01T00:00:00-03:00",
                    "source_record_id": f"{ibge}-{year}-{month:02d}-{etype}",
                    "count": 0, "kinds": [],
                })
                e["count"] += count
                if orig not in e["kinds"]:
                    e["kinds"].append(orig)
    events = []
    for e in agg.values():
        e["original_category"] = " + ".join(e.pop("kinds"))
        events.append(e)
    report["last_day"] = f"{year}-{last:02d}-28" if last == 2 else f"{year}-{last:02d}-{30 if last in (4, 6, 9, 11) else 31}"
    return events, report


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--pdf", help="local copy of the report (downloaded if omitted)")
    ap.add_argument("--names", help="JSON file {normalized name: ibge code} (read from the database if omitted)")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--sql-out", help="write the SQL to this file instead of running it")
    args = ap.parse_args()

    path = args.pdf
    if not path:
        url = find_report_url()
        print("downloading", url, flush=True)
        path = os.path.join(tempfile.mkdtemp(), "pr_mortes.pdf")
        with open(path, "wb") as f:
            f.write(http_get(url))

    if args.names:
        ibge_by_name = json.load(open(args.names))
    else:
        rows = sql("select city_ibge_code, name from geo_areas where area_type = 'MUNICIPALITY' and state_code = 'PR'")
        ibge_by_name = {norm(r["name"]): r["city_ibge_code"] for r in rows}

    events, report = parse(pdf_text(path), ibge_by_name)
    total = sum(e["count"] for e in events)
    print(f"period {report['period']}: {report['rows']} municipality rows, {len(events)} events, "
          f"{total} victims", flush=True)
    if report["bad_totals"]:
        print("skipped, months don't add up to the total:", ", ".join(report["bad_totals"]))
    if report["unmatched"]:
        print("skipped, no IBGE match:", ", ".join(report["unmatched"]))
    if report["rows"] < 390:
        sys.exit(f"only {report['rows']} municipality rows parsed (Paraná has 399) — layout changed?")
    if args.dry_run:
        print("sample:", json.dumps(events[:2], ensure_ascii=False))
        return

    statements = [source_sql()] + [events_sql(events[i:i + 1000]) for i in range(0, len(events), 1000)] \
        + [finish_sql(report["last_day"])]
    if args.sql_out:
        with open(args.sql_out, "w") as f:
            f.write("\n".join(statements) + "\n")
        print("wrote", args.sql_out)
        return
    for s in statements:
        sql(s)
    print("done")


if __name__ == "__main__":
    main()
