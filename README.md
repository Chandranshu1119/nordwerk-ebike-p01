# Nordwerk e-bikes (P01): supply-chain analytics on Snowflake and dbt

End-to-end analytics project on a synthetic, SAP-style operational dataset for a fictional German e-bike manufacturer (Nordwerk): demand planning, procurement, production, inventory, maintenance, fulfilment and finance. All data is generated; no real company or customer data is used.

## Architecture

```
S3 (raw files) -> Snowflake P01_NORDWERK.RAW -> STG -> intermediate -> marts (dbt) -> Power BI
```

| Layer | Where | Status |
|---|---|---|
| Raw | `P01_NORDWERK.RAW`, 38 base tables, 5,636,956 rows | Loaded |
| Staging | `P01_NORDWERK.STG`, 38 views (pre-existing, untouched) | Present |
| dbt staging | `dbt/models/staging`, 38 pass-through models with explicit columns | Parses, not yet run |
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

## Run the dbt project

```bash
pip install dbt-snowflake
cp dbt/profiles.yml.example ~/.dbt/profiles.yml   # merge into your existing file; browser SSO, no password
cd dbt && dbt build
```

Models are created in `DBT_DEV_STG` (target schema + `_stg`), so the existing `STG` views are not touched.

## Data files

The full tables stay in Snowflake. This repo holds small samples and a script to export everything:

```bash
pip install snowflake-connector-python
export SNOWFLAKE_ACCOUNT=...  SNOWFLAKE_USER=...
python scripts/export_data.py samples   # ~100 rows per table into data/samples/
python scripts/export_data.py full      # gzipped CSVs + data/p01_raw_full.zip
python scripts/export_data.py release   # publishes the zip as a GitHub Release (public)
```
