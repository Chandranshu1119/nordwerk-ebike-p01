#!/usr/bin/env python3
"""Project governance checks on the dbt manifest (run after dbt parse).

Rules:
  layering     staging reads sources only; intermediate reads staging, intermediate
               or seeds; dimensions and facts read intermediate only; scenario marts
               read marts only; exposures use public marts only
  naming       stg_ / int_ / dim_ / fct_ / mart_ prefixes match the folder
  docs         every model and seed has a description; every mart column has a
               description and a data_type (enforced contract)
  tests        every model has at least one test; every mart has a grain test
               (unique, or unique_combination)

  python scripts/check_project.py [path/to/manifest.json]   (default dbt/target/manifest.json)
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

LAYER_PREFIX = {"staging": "stg_", "intermediate": "int_"}
MART_PREFIX = {"core": "dim_", "supply_chain": "fct_", "finance": "fct_", "scenario": "mart_"}


def layer(node):
    fqn = node["fqn"]
    if node["resource_type"] == "seed":
        return "seed"
    if node["resource_type"] == "source":
        return "source"
    if fqn[1] == "marts":
        return "scenario_mart" if fqn[2] == "scenario" else "mart"
    return fqn[1]


ALLOWED = {
    "staging": {"source"},
    "intermediate": {"staging", "intermediate", "seed"},
    "mart": {"intermediate"},
    "scenario_mart": {"mart", "scenario_mart"},
}


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "dbt" / "target" / "manifest.json"
    m = json.loads(path.read_text())
    nodes = {**m["nodes"], **m["sources"]}
    models = {k: n for k, n in m["nodes"].items() if n["resource_type"] == "model"}
    tests = [n for n in m["nodes"].values() if n["resource_type"] == "test"]
    tested = {}
    for t in tests:
        for dep in t["depends_on"]["nodes"]:
            tested.setdefault(dep, []).append(t)
    for u in m.get("unit_tests", {}).values():
        for dep in u["depends_on"]["nodes"]:
            if dep in models:
                tested.setdefault(dep, []).append(u)

    errors = []
    for uid, n in models.items():
        name, lyr = n["name"], layer(n)
        # naming
        prefix = LAYER_PREFIX.get(lyr) or MART_PREFIX.get(n["fqn"][2] if n["fqn"][1] == "marts" else "", "")
        if prefix and not name.startswith(prefix):
            errors.append(f"naming: {name} should start with {prefix}")
        # layering
        for dep in n["depends_on"]["nodes"]:
            dep_layer = layer(nodes[dep]) if dep in nodes else "unknown"
            if dep_layer not in ALLOWED[lyr]:
                errors.append(f"layering: {name} ({lyr}) must not read {nodes.get(dep, {}).get('name', dep)} ({dep_layer})")
        # docs
        if not n.get("description"):
            errors.append(f"docs: {name} has no description")
        if lyr in ("mart", "scenario_mart"):
            if not n["config"]["contract"]["enforced"]:
                errors.append(f"contract: {name} is not enforced")
            for col in n["columns"].values():
                if not col.get("description"):
                    errors.append(f"docs: {name}.{col['name']} has no description")
                if not col.get("data_type"):
                    errors.append(f"contract: {name}.{col['name']} has no data_type")
        # tests
        own = tested.get(uid, [])
        if not own:
            errors.append(f"tests: {name} has no tests")
        if lyr in ("mart", "scenario_mart"):
            grain = [t for t in own if t.get("test_metadata", {}).get("name") in ("unique", "unique_combination")]
            if not grain:
                errors.append(f"tests: {name} has no grain test (unique / unique_combination)")

    for n in m["nodes"].values():
        if n["resource_type"] == "seed" and not n.get("description"):
            errors.append(f"docs: seed {n['name']} has no description")
    for e in m["exposures"].values():
        for dep in e["depends_on"]["nodes"]:
            d = m["nodes"].get(dep)
            if not d or d.get("access") != "public":
                errors.append(f"exposure: {e['name']} uses {dep}, which is not a public mart")

    if errors:
        print("\n".join(sorted(errors)))
        sys.exit(f"{len(errors)} governance problem(s)")
    print(f"governance checks passed: {len(models)} models, {len(tests)} data tests, "
          f"{len(m.get('unit_tests', {}))} unit tests, {len(m['exposures'])} exposures")


if __name__ == "__main__":
    main()
