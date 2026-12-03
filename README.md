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
| dbt staging | `dbt/models/staging`, 38 typed models + 273 tests (incl. RAW = staging row counts) | Generated from `metadata/pipeline.yml`; built in dev; `dbt build`: 264 pass, 9 warn (the known data-quality flags), 0 errors; output identical to STG (38/38 models, 5,636,956 rows, row-hash match) |
| Intermediate | `dbt/models/intermediate`, 25 views + 2 seeds (reference data) | Business logic for every RAW table; unit-tested rules |
| Marts | `dbt/models/marts`, 27 tables with enforced contracts (521 typed, documented columns) | Built: `dbt build` 497 checks, 487 pass, 10 known warnings, 0 errors; 72/72 reconciliation checks; scenario KPIs match an independent recalculation |
| Lineage and docs | [`docs/lineage.md`](docs/lineage.md), [`docs/data_dictionary.md`](docs/data_dictionary.md), [`docs/data_validation.md`](docs/data_validation.md) | Generated from the dbt manifest; checked in CI |
| Environments | `DEV_*` (laptop), `CI_PR_<n>_*` (pull requests), `PROD_*` (GitHub Actions only), `ops/snowflake` | Live. Prod deployed by the service user on merge to `main`: 485 pass, 10 known warnings, 0 errors |
| Order simulator | `ops/snowflake/03_app.sql`, `simulator/`, `app/` | SAP-style order-to-cash app (Streamlit) writing to schema `APP`; 32 tests. See [`docs/simulator.md`](docs/simulator.md) |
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

One model per raw table, `stg_<table>`, materialized as views in the staging schema of the target (see Environments). The models are generated from metadata (see Metadata-driven pipeline), so they are one line each: `{{ stage_source('<table>') }}`.

What each model does:

- **Types** every column from text: `stg_text` (trim, empty string to NULL), `stg_number(col, scale)` (`TRY_TO_NUMBER(.., 38, scale)`), `stg_date` (`TRY_TO_DATE`). Raw columns are lowercase quoted names (`"run_id"`); the macros quote them, outputs are plain snake_case. One rename: PLANNER_DECISION `trigger` (a Snowflake reserved word) becomes `decision_trigger`. Checked against the full extract: none of the 364 casts drops or rounds a value.
- **Adds lineage and flags**: `_src_run_id` (scenario folder the row came from), `_row_hash`, `_is_exact_duplicate`, `_is_parent_copy`, plus `_dq_*` flags on 8 tables (negative quantities, missing amounts, invalid times, date sequence, zero quantities, duplicate customers and invoice docs). Rows are flagged, never dropped.
- **Tests** (235): one unique key per model per scenario folder, not-null keys, `run_id` must exist in `stg_runs`, and every `_dq_*` / duplicate flag as a test with a threshold: a known issue warns up to 1.5x its baseline count (`baseline:` in `metadata/pipeline.yml`) and fails the build above it, so a regression cannot hide behind a familiar warning; a rule without a baseline only warns.

**Scenarios and parent copies.** The data is a simulation: run `BASE` plus 8 branches (`B_BUF`, `B_CAP`, `B_EXP`, `B_FC`, `B_LT`, `B_SS`, `B_TERMS`, `CORR_01`) that fork from BASE on 2025-10-15. Each branch folder repeats BASE history from before the fork, still labelled `run_id = 'BASE'` (`_is_parent_copy = true`, about 43% of rows in transactional tables). Downstream models must either pick one scenario (`_src_run_id = '<RUN>'`, which gives its full timeline) or exclude `_is_parent_copy` when comparing runs; summing across folders counts BASE history up to 9 times.

Known data-quality counts in the current extract: LIPS delivered before goods issue 293, CUSTOMER_PAYMENT missing amount 202, AFRU negative values 168, VBRK due before billing 168, LIKP invalid time 135, MSEG zero quantity 92, RBKP exact duplicates 37, KNA1 duplicate customers 3 (KNA1 regions are also upper-cased).

## Intermediate layer and marts (dbt)

Strict layering: staging reads RAW, intermediate reads staging only, marts read intermediate only (scenario KPI marts also read other marts).

| Layer | Schema | Models |
|---|---|---|
| Seeds (reference data) | `<ENV>_STAGING` | `cost_types` (cost type -> cost group), `movement_types` (SAP movement type names) |
| Intermediate (views) | `<ENV>_INTERMEDIATE` | `int_scenarios`, `int_sales_order_lines`, `int_delivery_items`, `int_billing_items`, `int_customer_payments`, `int_credit_memos`, `int_returns`, `int_purchase_order_lines`, `int_purchase_requisitions`, `int_vendor_payments`, `int_production_orders`, `int_work_center_daily`, `int_inventory_daily`, `int_goods_movements`, `int_demand_forecast_weekly`, `int_document_flow`, `int_cost_postings`, `int_calendar`, `int_materials`, `int_bill_of_materials`, `int_routing_operations`, `int_customers`, `int_suppliers`, `int_work_centers`, `int_exchange_rates` |
| Marts: dimensions | `<ENV>_MARTS` | `dim_scenario`, `dim_date`, `dim_material`, `dim_bill_of_materials`, `dim_routing_operation`, `dim_customer`, `dim_supplier`, `dim_work_center`, `dim_exchange_rate` |
| Marts: supply chain facts | `<ENV>_MARTS` | `fct_sales_order_lines`, `fct_delivery_items`, `fct_returns`, `fct_purchase_requisitions`, `fct_purchase_order_lines`, `fct_production_orders`, `fct_work_center_daily`, `fct_inventory_daily`, `fct_goods_movements`, `fct_demand_forecast_weekly`, `fct_document_flow` |
| Marts: finance facts | `<ENV>_MARTS` | `fct_billing_items`, `fct_customer_payments`, `fct_credit_memos`, `fct_vendor_payments`, `fct_cost_postings` |
| Marts: scenario KPIs | `<ENV>_MARTS` | `mart_scenario_kpis_monthly` (scenario x month), `mart_scenario_comparison` (scenario vs BASE) |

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
| Forecast accuracy | 1 - WAPE on finished goods, SKU x week: forecast (rate per working day x working days) against quantity ordered that week. Components are excluded: their forecast is dependent (BOM) demand that customers never order. |
| Supplier days to pay | Supplier invoice date to payment date, counted in the payment month. |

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

Known data-quality items carried into the marts: supplier `S99` is on 109 PO lines (all scenarios) but missing from the supplier master (warns up to 164, fails above); one cost type per new lever must be mapped in `int_cost_postings` (an `Other` group fails the build).

## Lineage, governance and quality

- **Lineage:** [`docs/lineage.md`](docs/lineage.md) shows S3 -> RAW -> staging -> intermediate -> marts -> dashboards, every mart traced back to its RAW tables, and the three Power BI dashboards declared as dbt exposures. The interactive version (with SQL and columns) is the dbt docs site: `dbt docs generate && dbt docs serve`, published to GitHub Pages by the deploy workflow.
- **Interface:** all marts are `access: public` with enforced contracts; intermediate models are `protected`. Each mart group has an owning team (`models/_governance`). Column descriptions come from one glossary, `metadata/glossary.yml` ([data dictionary](docs/data_dictionary.md)).
- **Quality:** every build reconciles RAW = staging (row counts per table) and staging = marts (19 count and amount checks), and tests the grain of every model, the foreign keys and the business rules. See [`docs/data_validation.md`](docs/data_validation.md) for the review, the Snowflake reconciliation (72/72) and all controls.
- **Governance in CI:** `scripts/check_project.py` enforces the layers (staging reads sources, intermediate reads staging, dimensions and facts read intermediate, scenario marts read marts, dashboards read public marts), naming, documentation, contracts and tests on every model.

| Script | Purpose |
|---|---|
| `scripts/generate_dbt_from_metadata.py` | Staging sources, models and tests from `metadata/pipeline.yml` |
| `scripts/sync_mart_columns.py` | Mart column docs from the glossary; checks every column has a type |
| `scripts/check_project.py` | Governance rules on the dbt manifest |
| `scripts/generate_lineage_docs.py` | `docs/lineage.md` and `docs/data_dictionary.md` from the manifest |

## Metadata-driven pipeline

`metadata/pipeline.yml` is the single source of truth for ingestion and staging. One entry per raw table:

```yaml
- name: kna1
  description: Customer master (SAP KNA1)
  domain: Sales and delivery
  load: {scope: master, file: KNA1.csv}      # scenario: raw/run_id=<RUN>/  master: raw/master/
  primary_key: [customer_id]
  columns:
  - {name: customer_id, type: text}
  - {name: discount_pct, type: number, scale: 6}
  - {name: region, type: text, post_hash: upper}
  dq_rules:
  - {name: duplicate_entity, expression: "...", description: ...}
```

What reads it:

| Consumer | What it does |
|---|---|
| `scripts/generate_dbt_from_metadata.py` | Validates the metadata (types, scales, keys, reserved words), then writes `_sources.yml` (each table carries its metadata in `meta.pipeline`), the 38 one-line `stg_<table>.sql` models and `_stg_models.yml` (keys, `run_id`, flags and DQ-rule tests). `--check` fails CI if the files are out of date. |
| `macros/stage_source.sql` | Builds each staging model at compile time from the metadata: cast per column type, rename, scenario lineage, row hash, duplicate and parent-copy flags, one `_dq_<rule>` flag per rule. |
| `macros/load_raw.sql` | `dbt run-operation load_raw` writes `COPY INTO RAW.<TABLE>` from the S3 stage for every table (dry run by default; `--args '{dry_run: false}'` to load). Idempotent per file: files are copied into a temporary table and only paths not yet in `_SRC_FILE` are inserted, so re-runs never duplicate rows (this does not depend on Snowflake's 64-day load history). Every load is logged to `OPS.PIPELINE_LOAD_LOG`. |

To add or change a table: edit the metadata, run `python scripts/generate_dbt_from_metadata.py`, commit both. The refactor was checked against the previous hand-written models: all 38 compile to the same SQL, and the 235 staging tests are the same.

## Environments

| Target | Schemas | Who builds it | Role |
|---|---|---|---|
| `dev` | `DEV_STAGING`, `DEV_INTERMEDIATE`, `DEV_MARTS` | developers, from a laptop | `P01_DEVELOPER` |
| `ci` | `CI_PR_<n>_STAGING` / `_INTERMEDIATE` / `_MARTS`, dropped after the run | GitHub Actions, on every pull request | `P01_DEVELOPER` |
| `prod` | `PROD_STAGING`, `PROD_INTERMEDIATE`, `PROD_MARTS` | GitHub Actions, on merge to `main` | `P01_TRANSFORMER` |
| `loader` | `RAW`, `OPS` | GitHub Actions, on demand | `P01_LOADER` |

Power BI and analysts read `PROD_MARTS` through `P01_REPORTER` (read-only). Schema names follow one rule, `<ENV>_<LAYER>`, from `macros/generate_schema_name.sql`; the environment is the target's schema in the profile (`DEV`, `PROD`, `CI_PR_<n>`). Only the deploy workflow's service user can write the `PROD_*` schemas.

Workflows:

- `.github/workflows/dbt_ci.yml` (pull request): metadata check and `dbt parse` with no credentials, then a full `dbt build` in the PR's own schemas, which are dropped afterwards.
- `.github/workflows/dbt_deploy.yml` (merge to `main` or manual): optional `load_raw`, `dbt build --target prod`, `dbt docs generate`. It runs in the GitHub environment `production`, which can require an approval.

### One-time setup (done 2026-12-03; repeat only for a new account)

1. Snowflake (admin): create a key pair for the service user, put the public key into `ops/snowflake/01_environments.sql`, and run that script. It creates the roles, the `P01_TRANSFORM_WH` warehouse, the `OPS` and prod schemas, and the service user `P01_DBT_SVC`.
   ```bash
   openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out p01_dbt_svc.p8 -nocrypt
   openssl rsa -in p01_dbt_svc.p8 -pubout -out p01_dbt_svc.pub    # paste the body (no header lines)
   ```
2. GitHub: create the environment `production` and add secrets `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER` (`P01_DBT_SVC`) and `SNOWFLAKE_PRIVATE_KEY` (contents of the `.p8` file). Then set the repository variable `SNOWFLAKE_ENABLED` to `true`; until then the Snowflake jobs are skipped and only the offline checks run.
3. Optional cleanup: `ops/snowflake/02_cleanup_legacy.sql` drops the schemas from earlier naming (`DBT_DEV_*`, `DBT_SHARMA_*`) and the legacy `STG` views.

### Ingestion status

RAW holds a one-time load of the full extract (38 tables, 5.6M rows, loaded 2026-11-28); every build checks RAW = staging and prod checks its freshness. `load_raw` is the metadata-driven path for the next extract and has not loaded a real file yet:

- The S3 stage `RAW.P01_RAW_PUBLIC_STG` exists but listing it returns 403 Access Denied, so `load_raw` cannot read files yet. Fix the stage credentials or storage integration first.
- Check `desc stage RAW.P01_RAW_PUBLIC_STG`: the stage URL must point at the bucket root, so that file paths start with `raw/` like the existing `_SRC_FILE` values (`raw/run_id=BASE/AFKO.csv`). Staging reads the scenario and the master flag from that path.
- Run `load_raw` as a dry run first, then for one table.

### Local development

```bash
python -m venv .venv && .venv/bin/pip install -r requirements.txt   # dbt-core 1.12, as in CI and prod
source .venv/bin/activate
cp dbt/profiles.yml.example ~/.dbt/profiles.yml   # merge into your file (schema: DEV)
cd dbt && dbt build                               # builds DEV_STAGING / DEV_INTERMEDIATE / DEV_MARTS
```

Expected result: everything passes except 10 warnings for the known data-quality issues (see `docs/data_validation.md`). Each warns up to 1.5x its known count and fails the build above that.

## Design decisions

| Decision | Why |
|---|---|
| One dbt engine everywhere: dbt-core 1.12 (`requirements.txt`) | Dev, CI and prod must run the same engine, or a build can pass locally and fail in prod. The project refuses to compile on any other version (dbt Fusion 2.x included). Upgrades go through a pull request. |
| Changes reach `main` only through pull requests | Each PR builds and tests in its own `CI_PR_<n>_*` schemas; merging deploys prod. |
| Full refresh, no incremental models or snapshots | 5.6M static rows build in under a minute on an X-Small warehouse. Incremental logic would add risk with no gain; revisit when RAW receives regular increments. |
| No semantic layer | KPIs are defined once, in the scenario marts and the README; Power BI reads them directly. Revisit if several BI tools need the same metrics. |
| Every RAW table is modelled through to a mart | Some marts (document flow, exchange rates) have no dashboard yet; they are kept so analysts can reach every source through the governed interface. |
| Known data-quality issues warn, with a ceiling | The extract is fixed and the issues are documented; a jump above 1.5x the known count fails the build. |

## Data

All data is synthetic (no real company, customer or personal data).

- **Samples** (in this repo): `data/samples/` holds the first 100 rows of each of the 38 `P01_NORDWERK.RAW` tables as CSV (ordered by the first column), to browse the schema.
- **Full data** (GitHub Release): [`data-v1`](https://github.com/Chandranshu1119/nordwerk-ebike-p01/releases/tag/data-v1) has `p01_raw_full.zip` (about 50 MB, 38 gzipped CSVs, 5,636,956 rows).

```bash
gh release download data-v1 --repo Chandranshu1119/nordwerk-ebike-p01 --pattern 'p01_raw_full.zip'
unzip p01_raw_full.zip -d data/full   # data/full/ and *.zip are gitignored
```

Regenerate with `python scripts/export_data.py samples full` (needs `snowflake-connector-python` and SELECT on `P01_NORDWERK.RAW`; set `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, and `SNOWFLAKE_AUTHENTICATOR=snowflake` for a password prompt).
