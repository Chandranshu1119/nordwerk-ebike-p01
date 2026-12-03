#!/usr/bin/env python3
"""Keep mart column documentation in step with metadata/glossary.yml.

Every mart has an enforced contract: each column is listed in
dbt/models/marts/_marts.yml with its data_type. This script sets every column's
description from the glossary (<name>_vs_base is derived from <name>) and fails
if a column has no glossary entry or no data_type.

  python scripts/sync_mart_columns.py                   # rewrite descriptions
  python scripts/sync_mart_columns.py --check           # CI: fail if out of date
  python scripts/sync_mart_columns.py --types FILE      # bootstrap columns and types from
                                                        # Snowflake: TABLE.COLUMN:TYPE|...
"""
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
GLOSSARY = ROOT / "metadata" / "glossary.yml"
MARTS = ROOT / "dbt" / "models" / "marts" / "_marts.yml"
HEADER = ("# Mart contracts and documentation. Column descriptions come from metadata/glossary.yml\n"
          "# (scripts/sync_mart_columns.py); change them there. Data types are enforced (contract).\n")


def describe(name, glossary):
    if name in glossary:
        return glossary[name]
    if name.endswith("_vs_base") and name[:-8] in glossary:
        base = glossary[name[:-8]].rstrip(".")
        return f"Change against BASE in: {base[0].lower() + base[1:]}."
    return None


def contract_type(snowflake_type):
    """Snowflake type -> contract type. Integers widen to number(38,0); decimals keep their scale."""
    t = snowflake_type.upper()
    if t.startswith("NUMBER("):
        scale = t[7:-1].split(",")[1]
        return f"number(38,{scale})"
    return {"TEXT": "varchar", "BOOLEAN": "boolean", "DATE": "date",
            "TIMESTAMP_NTZ": "timestamp_ntz", "TIMESTAMP_LTZ": "timestamp_ltz", "FLOAT": "float"}[t]


def bootstrap(doc, types_file):
    table_cols = {}
    for entry in Path(types_file).read_text().strip().split("|"):
        qualified, typ = entry.split(":", 1)
        table, col = qualified.split(".")
        table_cols.setdefault(table.lower(), []).append((col.lower(), contract_type(typ)))
    for model in doc["models"]:
        existing = {c["name"]: c for c in model.get("columns", [])}
        cols = []
        for name, typ in table_cols[model["name"]]:
            col = existing.pop(name, {"name": name})
            col = {"name": name, "data_type": typ, **{k: v for k, v in col.items() if k not in ("name", "data_type")}}
            cols.append(col)
        if existing:
            sys.exit(f"{model['name']}: documented columns not in table: {sorted(existing)}")
        model["columns"] = cols


def main():
    args = sys.argv[1:]
    glossary = yaml.safe_load(GLOSSARY.read_text())["columns"]
    doc = yaml.safe_load(MARTS.read_text())
    if "--types" in args:
        bootstrap(doc, args[args.index("--types") + 1])
    problems = []
    for model in doc["models"]:
        for col in model.get("columns", []):
            desc = describe(col["name"], glossary)
            if desc is None:
                problems.append(f"{model['name']}.{col['name']}: no glossary entry")
            else:
                col["description"] = desc
            if "data_type" not in col:
                problems.append(f"{model['name']}.{col['name']}: no data_type")
        # description key first after name for readability
        model["columns"] = [{"name": c["name"], "data_type": c.get("data_type"), "description": c.get("description"),
                             **{k: v for k, v in c.items() if k not in ("name", "data_type", "description")}}
                            for c in model.get("columns", [])]
    if problems:
        sys.exit("\n".join(problems))
    body = HEADER + yaml.safe_dump(doc, sort_keys=False, width=200, allow_unicode=True)
    if "--check" in args:
        if MARTS.read_text() != body:
            sys.exit("_marts.yml is out of date with metadata/glossary.yml: run python scripts/sync_mart_columns.py")
        print("mart documentation is up to date with the glossary")
        return
    MARTS.write_text(body)
    n = sum(len(m.get("columns", [])) for m in doc["models"])
    print(f"wrote {MARTS.relative_to(ROOT)}: {len(doc['models'])} models, {n} columns")


if __name__ == "__main__":
    main()
