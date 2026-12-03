# Nordwerk e-bikes (P01): supply-chain analytics on Snowflake and dbt

End-to-end analytics project on a synthetic, SAP-style operational dataset for a fictional German e-bike manufacturer (Nordwerk): demand planning, procurement, production, inventory, maintenance, fulfilment and finance. All data is generated; no real company or customer data is used.

## Architecture

```
S3 (raw files) -> Snowflake RAW -> dbt: staging -> intermediate -> marts -> Power BI
```

| Layer | Where | Status |
|---|---|---|
| Raw | `P01_NORDWERK.RAW`, 38 base tables, 5,636,956 rows | Loaded |
| Staging (legacy) | `P01_NORDWERK.STG`, 38 hand-made views | Present; replaced by dbt staging |
| dbt staging | `dbt/models/staging`, 38 typed models + 235 tests | Built in `DBT_DEV_STG`; `dbt build`: 264 pass, 9 warn (the known data-quality flags), 0 errors; output identical to STG (38/38 models, 5,636,956 rows, row-hash match) |
| Intermediate | `dbt/models/intermediate`, 15 views in `DBT_DEV_INT` | Built; tests pass |
| Marts | `dbt/models/marts`, 17 tables in `DBT_DEV_MARTS` | Built; tests pass (1 known warning); scenario KPIs match an independent recalculation |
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

## Intermediate layer and marts (dbt)

Strict layering: staging reads RAW, intermediate reads staging only, marts read intermediate only (scenario KPI marts also read other marts).

| Layer | Schema | Models |
|---|---|---|
| Intermediate (views) | `DBT_DEV_INT` | `int_scenarios`, `int_sales_order_lines`, `int_delivery_items`, `int_billing_items`, `int_customer_payments`, `int_purchase_order_lines`, `int_production_orders`, `int_work_center_daily`, `int_inventory_daily`, `int_cost_postings`, `int_calendar`, `int_materials`, `int_customers`, `int_suppliers`, `int_work_centers` |
| Marts: dimensions | `DBT_DEV_MARTS` | `dim_scenario`, `dim_date`, `dim_material`, `dim_customer`, `dim_supplier`, `dim_work_center` |
| Marts: facts | `DBT_DEV_MARTS` | `fct_sales_order_lines`, `fct_delivery_items`, `fct_purchase_order_lines`, `fct_production_orders`, `fct_work_center_daily`, `fct_inventory_daily`, `fct_billing_items`, `fct_customer_payments`, `fct_cost_postings` |
| Marts: scenario KPIs | `DBT_DEV_MARTS` | `mart_scenario_kpis_monthly` (scenario x month), `mart_scenario_comparison` (scenario vs BASE) |

**Scenario rule.** `scenario_id` is the run folder. Each folder holds a complete timeline (BASE history up to the 2025-10-15 fork, then the scenario's own rows), so within one scenario nothing is double counted. Every fact carries `scenario_id`; never sum across scenarios.

**Business definitions**

| KPI | Definition |
|---|---|
| OTIF | Accepted order line, promised inside the data window, fully delivered on or before the promise date. Counted in the promise month. |
| Supplier on time | PO line whose first goods receipt is on or before the confirmed delivery date. Counted in the confirmed delivery month. |
| Finished-goods stock-out rate | Share of finished-good SKU-days with no stock on hand while customer orders are open. |
| Gross margin | Billed revenue minus billed quantity x standard cost. |
| Operational cost | All cost postings: penalties, rush/expedite freight, rush premium, scrap, holding, extra shifts, price/FX/inventory variances. Penalties equal the late-delivery credit memos, so they are not added twice. |
| Capacity utilization | Confirmed operation minutes / (machines x minutes per day x capacity factor - downtime), working days only. |
| Throughput days | Production order release to finish. Plan adherence is not compared, because the LT scenarios change the planned lead time itself. |

`mart_scenario_kpis_monthly` stores additive numerators and denominators, so rates can be re-aggregated over any period. `mart_scenario_comparison` covers the 12 full months after the fork (2025-11 to 2026-10).

**Results (comparison window, 2025-11 to 2026-10)**

| Scenario | Change | OTIF | FG stock-out | Avg stock (EUR M) | Penalties (EUR k) | Margin after operational cost vs BASE (EUR k) |
|---|---|---|---|---|---|---|
| CORR_01 | P90 lead times + safety days + buffer + seasonal forecast | 95.0% | 1.1% | 14.2 | 9 | -291 |
| B_LT | lead times set to observed P90 | 86.7% | 11.4% | 13.4 | 132 | -767 |
| B_FC | seasonal forecast | 67.1% | 23.6% | 7.2 | 744 | +1,200 |
| B_CAP | third partial shift | 64.9% | 24.8% | 7.2 | 803 | +475 |
| B_SS | more safety days | 63.0% | 27.9% | 8.2 | 790 | +88 |
| BASE | as-is | 61.8% | 29.2% | 8.0 | 784 | 0 |
| B_TERMS | dealer terms capped at 45 days | 61.8% | 29.2% | 8.0 | 784 | 0 (cash: 44.4 vs 45.8 days to pay) |
| B_BUF | +3 days promise buffer | 61.7% | 29.2% | 8.0 | 783 | 0 |
| B_EXP | air freight pre-approved | 61.6% | 29.3% | 7.6 | 852 | +208 |

Reading: stale planned lead times are the root cause of poor service (suppliers deliver on time only about 33% of the time). Fixing lead times (B_LT, CORR_01) lifts OTIF to 87-95% but roughly doubles stock, and the holding cost outweighs the extra margin in the first year. The seasonal forecast (B_FC) is the best single lever on profit. The promise buffer and pre-approved air freight change almost nothing.

Validation: the 9 headline KPIs for all 9 scenarios were recomputed independently from the raw extract (DuckDB) and match the mart exactly. Two reconciliation tests check that revenue and the monthly scorecard add up to the facts.

Known data-quality items carried into the marts: supplier `S99` is on 36 PO lines but missing from the supplier master (warning test); one cost type per new lever must be mapped in `int_cost_postings` (an `Other` group fails the build).

## Run the dbt project

```bash
pip install dbt-snowflake
cp dbt/profiles.yml.example ~/.dbt/profiles.yml   # merge into your existing file
cd dbt && dbt build                      # or layer by layer: --select staging, intermediate, marts
```

The role in the profile needs SELECT on RAW and CREATE SCHEMA on the database (granted to `CLAUDE_ROLE`):

```sql
grant create schema on database P01_NORDWERK to role CLAUDE_ROLE;
```

Expected result: staging 264 pass and 9 warnings (the data-quality flags listed above); intermediate all pass; marts 60 pass and 1 warning (supplier S99). Warnings report counts and do not fail the build.

## Data

All data is synthetic (no real company, customer or personal data).

- **Samples** (in this repo): `data/samples/` holds the first 100 rows of each of the 38 `P01_NORDWERK.RAW` tables as CSV (ordered by the first column), to browse the schema.
- **Full data** (GitHub Release): [`data-v1`](https://github.com/Chandranshu1119/nordwerk-ebike-p01/releases/tag/data-v1) has `p01_raw_full.zip` (about 50 MB, 38 gzipped CSVs, 5,636,956 rows).

```bash
gh release download data-v1 --repo Chandranshu1119/nordwerk-ebike-p01 --pattern 'p01_raw_full.zip'
unzip p01_raw_full.zip -d data/full   # data/full/ and *.zip are gitignored
```

Regenerate with `python scripts/export_data.py samples full` (needs `snowflake-connector-python` and SELECT on `P01_NORDWERK.RAW`; set `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, and `SNOWFLAKE_AUTHENTICATOR=snowflake` for a password prompt).
