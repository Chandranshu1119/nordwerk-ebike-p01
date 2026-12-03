# Nordwerk e-bikes (P01): supply-chain analytics on Snowflake and dbt

End-to-end analytics project on a synthetic, SAP-style operational dataset for a fictional German e-bike manufacturer (Nordwerk): demand planning, procurement, production, inventory, maintenance, fulfilment and finance. All data is generated; no real company or customer data is used.

## Architecture

```
S3 (raw files) -> Snowflake P01_NORDWERK.RAW -> STG -> intermediate -> marts (dbt) -> Power BI
```

| Layer | Where | Status |
|---|---|---|
| Raw | `P01_NORDWERK.RAW`, 38 base tables, 5,636,956 rows | Loaded |
| Staging (legacy) | `P01_NORDWERK.STG`, 38 hand-made views | Present; replaced by dbt staging |
| dbt staging | `dbt/models/staging`, 38 typed models + 235 tests | Built in `DBT_DEV_STG`; `dbt build`: 264 pass, 9 warn (the known data-quality flags), 0 errors; output identical to STG (38/38 models, 5,636,956 rows, row-hash match) |
| Intermediate and marts | not started | Planned |
| Dashboards | not started | Planned |

## Raw tables (38)

Names follow SAP conventions. The domain grouping below is based on standard SAP table meanings and has not yet been checked column by column.

| Domain | Tables |
|---|---|
| Sales and delivery | VBAK, VBAP, VBEP, LIKP, LIPS, VBRK, VBRP, RETURN, CREDIT_MEMO, CUSTOMER_PAYMENT, PRICE_CONDITIONS, KNA1 |
| Procurement | EBAN, EKKO, EKPO, EINA, RBKP, VENDOR_PAYMENT, LFA1 |
| Production and maintenance | AFKO, AFRU, PLPO, STPO, CRHD, EQUI, MACHINE_DOWNTIME |
| Inventory | MARA, MARD_SNAPSHOT, MKPF, MSEG, DOCUMENT_FLOW |
| Planning and decisions | MPOP_FORECAST, PLAN_PARAMS, PLANNER_DECISION, RUNS |
| Finance and reference | COST_POSTING, EXCHANGE_RATES, DIM_DATE |

Larger tables: DOCUMENT_FLOW (~1.58M rows), MSEG (~1.30M), MARD_SNAPSHOT (~0.94M), MKPF (~0.33M).

## Staging layer (dbt)

One model per raw table, `stg_<table>`, materialized as views in `<target schema>_STG` (e.g. `DBT_DEV_STG`), so the legacy `STG` views are not touched.

What each model does:

- **Types** every column from text: `stg_text` (trim, empty string to NULL), `stg_number(col, scale)` (`TRY_TO_NUMBER(.., 38, scale)`), `stg_date` (`TRY_TO_DATE`). Raw columns are lowercase quoted names (`"run_id"`); the macros quote them, outputs are plain snake_case. One rename: PLANNER_DECISION `trigger` (a Snowflake reserved word) becomes `decision_trigger`. Checked against the full extract: none of the 364 casts drops or rounds a value.
- **Adds lineage and flags**: `_src_run_id` (scenario folder the row came from), `_row_hash`, `_is_exact_duplicate`, `_is_parent_copy`, plus `_dq_*` flags on 8 tables (negative quantities, missing amounts, invalid times, date sequence, zero quantities, duplicate customers and invoice docs). Rows are flagged, never dropped.
- **Tests** (235): one unique key per model per scenario folder, not-null keys, `run_id` must exist in `stg_runs`, and every `_dq_*` / duplicate flag as a warning so `dbt build` reports the counts.

**Scenarios and parent copies.** The data is a simulation: run `BASE` plus 8 branches (`B_BUF`, `B_CAP`, `B_EXP`, `B_FC`, `B_LT`, `B_SS`, `B_TERMS`, `CORR_01`) that fork from BASE on 2025-10-15. Each branch folder repeats BASE history from before the fork, still labelled `run_id = 'BASE'` (`_is_parent_copy = true`, about 43% of rows in transactional tables). Downstream models must either pick one scenario (`_src_run_id = '<RUN>'`, which gives its full timeline) or exclude `_is_parent_copy` when comparing runs; summing across folders counts BASE history up to 9 times.

Known data-quality counts in the current extract: LIPS delivered before goods issue 293, CUSTOMER_PAYMENT missing amount 202, AFRU negative values 168, VBRK due before billing 168, LIKP invalid time 135, MSEG zero quantity 92, RBKP exact duplicates 37, KNA1 duplicate customers 3 (KNA1 regions are also upper-cased).

## Run the dbt project

```bash
pip install dbt-snowflake
cp dbt/profiles.yml.example ~/.dbt/profiles.yml   # merge into your existing file
cd dbt && dbt build --select staging
```

The role in the profile needs SELECT on RAW and CREATE SCHEMA on the database (granted to `CLAUDE_ROLE`):

```sql
grant create schema on database P01_NORDWERK to role CLAUDE_ROLE;
```

Expected result: 273 nodes, 264 pass and 9 warnings. The warnings are the data-quality flags listed above (8 `_dq_*` flags plus RBKP exact duplicates); they report counts and do not fail the build.

## Data

All data is synthetic (no real company, customer or personal data).

- **Samples** (in this repo): `data/samples/` holds the first 100 rows of each of the 38 `P01_NORDWERK.RAW` tables as CSV (ordered by the first column), to browse the schema.
- **Full data** (GitHub Release): [`data-v1`](https://github.com/Chandranshu1119/nordwerk-ebike-p01/releases/tag/data-v1) has `p01_raw_full.zip` (about 50 MB, 38 gzipped CSVs, 5,636,956 rows).

```bash
gh release download data-v1 --repo Chandranshu1119/nordwerk-ebike-p01 --pattern 'p01_raw_full.zip'
unzip p01_raw_full.zip -d data/full   # data/full/ and *.zip are gitignored
```

Regenerate with `python scripts/export_data.py samples full` (needs `snowflake-connector-python` and SELECT on `P01_NORDWERK.RAW`; set `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, and `SNOWFLAKE_AUTHENTICATOR=snowflake` for a password prompt).
