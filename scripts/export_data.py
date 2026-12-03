#!/usr/bin/env python3
"""Export P01_NORDWERK.RAW from Snowflake: samples for the repo, full gzipped CSVs for a GitHub Release.

Setup:  pip install snowflake-connector-python
Env:    SNOWFLAKE_ACCOUNT, SNOWFLAKE_USER (browser SSO by default, no password stored)
        optional: SNOWFLAKE_ROLE (default CLAUDE_ROLE), SNOWFLAKE_WAREHOUSE,
                  SNOWFLAKE_AUTHENTICATOR=snowflake for password login (prompted, not stored)
Usage:  python scripts/export_data.py samples | full | release   (or several: samples full)
"""
import csv, getpass, gzip, os, subprocess, sys, zipfile
from pathlib import Path
import snowflake.connector

ROOT = Path(__file__).resolve().parent.parent
DB, SCHEMA = "P01_NORDWERK", "RAW"


def connect():
    auth = os.environ.get("SNOWFLAKE_AUTHENTICATOR", "externalbrowser")
    pwd = os.environ.get("SNOWFLAKE_PASSWORD")
    if auth == "snowflake" and not pwd:
        pwd = getpass.getpass("Snowflake password: ")
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        authenticator=auth,
        password=pwd,
        client_store_temporary_credential=True,
        role=os.environ.get("SNOWFLAKE_ROLE", "CLAUDE_ROLE") or None,
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE"),
        database=DB,
        schema=SCHEMA,
    )


def tables(cur):
    cur.execute(f"SELECT table_name FROM {DB}.INFORMATION_SCHEMA.TABLES "
                f"WHERE table_schema = '{SCHEMA}' AND table_type = 'BASE TABLE' ORDER BY 1")
    return [r[0] for r in cur.fetchall()]


def dump(cur, query, path, gz=False):
    cur.execute(query)
    opener = (lambda p: gzip.open(p, "wt", newline="", encoding="utf-8")) if gz else \
             (lambda p: open(p, "w", newline="", encoding="utf-8"))
    with opener(path) as f:
        w = csv.writer(f)
        w.writerow([c[0] for c in cur.description])
        while True:
            rows = cur.fetchmany(50000)
            if not rows:
                break
            w.writerows(rows)


def main(modes):
    if not modes or any(m not in ("samples", "full", "release") for m in modes):
        sys.exit(__doc__)
    conn = connect() if any(m != "release" for m in modes) else None
    for mode in modes:
        run(mode, conn)


def run(mode, conn):
    if mode == "release":
        zpath = ROOT / "data" / "p01_raw_full.zip"
        subprocess.run(["gh", "release", "create", "data-v1", str(zpath),
                        "--title", "P01 raw data (synthetic), v1",
                        "--notes", "Synthetic SAP-style data for Nordwerk e-bikes (P01): 38 tables as gzipped CSV. No real data."],
                       check=True, cwd=ROOT)
        return
    cur = conn.cursor()
    out = ROOT / "data" / ("samples" if mode == "samples" else "full")
    out.mkdir(parents=True, exist_ok=True)
    for t in tables(cur):
        if mode == "samples":
            dump(cur, f'SELECT * FROM {DB}.{SCHEMA}."{t}" ORDER BY 1 LIMIT 100', out / f"{t}.csv")
        else:
            dump(cur, f'SELECT * FROM {DB}.{SCHEMA}."{t}"', out / f"{t}.csv.gz", gz=True)
        print(f"{mode}: {t}")
    if mode == "full":
        with zipfile.ZipFile(ROOT / "data" / "p01_raw_full.zip", "w", zipfile.ZIP_STORED) as z:
            for f in sorted(out.glob("*.csv.gz")):
                z.write(f, f.name)


if __name__ == "__main__":
    main(sys.argv[1:])
