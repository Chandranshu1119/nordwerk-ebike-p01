# Data validation report

Senior data engineering review of the whole data layer, 2026-12-03. Three questions:
does every row arrive (completeness), are the numbers right (accuracy), and is the
build guarded so it stays that way (controls).

## 1. Completeness: RAW to marts reconciliation (Snowflake)

Run in Snowflake against the built layers (dev schemas built from this code). Every
check compares the same measure on both sides of a layer boundary. **72 of 72 match.**

- RAW -> staging: row counts for all 38 tables (5,636,956 rows).
- Staging -> intermediate: scenario rows (exact duplicates removed) of every transactional source.
- Intermediate -> marts: row counts for every fact and dimension.
- Amounts: revenue, operational cost, cash collected, ordered and delivered quantity, OTIF lines,
  from staging through the facts to the monthly scenario mart.
- Orphans: sales order lines without a customer (0); billing items without a header (0).

<details><summary>All 72 checks</summary>

| Check | Left | Right | Result |
|---|---|---|---|
| `amount.collected stg=fct` | 719828597.60 | 719828597.60 | match |
| `amount.cost fct=monthly` | 101523667.22 | 101523667.22 | match |
| `amount.cost stg=fct` | 101523667.22 | 101523667.22 | match |
| `amount.delivered_qty stg_lips=fct_sol` | 808799 | 808799 | match |
| `amount.ordered_qty stg_vbap=fct_sol` | 837855 | 837855 | match |
| `amount.otif_lines fct=monthly` | 84234 | 84234 | match |
| `amount.revenue fct=monthly` | 766790610.40 | 766790610.40 | match |
| `amount.revenue stg_vbrp=fct` | 766790610.40 | 766790610.40 | match |
| `comparison.rows` | 9 | 9 | match |
| `int_vs_mart.billing_items` | 121557 | 121557 | match |
| `int_vs_mart.cost_postings` | 130074 | 130074 | match |
| `int_vs_mart.customer_payments` | 98359 | 98359 | match |
| `int_vs_mart.delivery_items` | 121557 | 121557 | match |
| `int_vs_mart.dim_customer` | 303 | 303 | match |
| `int_vs_mart.dim_date` | 822 | 822 | match |
| `int_vs_mart.dim_material` | 127 | 127 | match |
| `int_vs_mart.dim_scenario` | 9 | 9 | match |
| `int_vs_mart.dim_supplier` | 12 | 12 | match |
| `int_vs_mart.dim_work_center` | 7 | 7 | match |
| `int_vs_mart.inventory_daily` | 938403 | 938403 | match |
| `int_vs_mart.production_orders` | 104518 | 104518 | match |
| `int_vs_mart.purchase_order_lines` | 12797 | 12797 | match |
| `int_vs_mart.sales_order_lines` | 118503 | 118503 | match |
| `int_vs_mart.work_center_daily` | 36099 | 36099 | match |
| `orphan.billing_without_header` | 121557 | 121557 | match |
| `orphan.sol_customer` | 0 | 0 | match |
| `raw_vs_stg.afko` | 104518 | 104518 | match |
| `raw_vs_stg.afru` | 160584 | 160584 | match |
| `raw_vs_stg.cost_posting` | 130074 | 130074 | match |
| `raw_vs_stg.credit_memo` | 29587 | 29587 | match |
| `raw_vs_stg.crhd` | 7 | 7 | match |
| `raw_vs_stg.customer_payment` | 98359 | 98359 | match |
| `raw_vs_stg.dim_date` | 822 | 822 | match |
| `raw_vs_stg.document_flow` | 1584019 | 1584019 | match |
| `raw_vs_stg.eban` | 12797 | 12797 | match |
| `raw_vs_stg.eina` | 59 | 59 | match |
| `raw_vs_stg.ekko` | 7821 | 7821 | match |
| `raw_vs_stg.ekpo` | 12797 | 12797 | match |
| `raw_vs_stg.equi` | 23 | 23 | match |
| `raw_vs_stg.exchange_rates` | 573 | 573 | match |
| `raw_vs_stg.kna1` | 303 | 303 | match |
| `raw_vs_stg.lfa1` | 12 | 12 | match |
| `raw_vs_stg.likp` | 103260 | 103260 | match |
| `raw_vs_stg.lips` | 121557 | 121557 | match |
| `raw_vs_stg.machine_downtime` | 16209 | 16209 | match |
| `raw_vs_stg.mara` | 127 | 127 | match |
| `raw_vs_stg.mard_snapshot` | 938403 | 938403 | match |
| `raw_vs_stg.mkpf` | 326096 | 326096 | match |
| `raw_vs_stg.mpop_forecast` | 135128 | 135128 | match |
| `raw_vs_stg.mseg` | 1297017 | 1297017 | match |
| `raw_vs_stg.plan_params` | 1526 | 1526 | match |
| `raw_vs_stg.planner_decision` | 1089 | 1089 | match |
| `raw_vs_stg.plpo` | 125 | 125 | match |
| `raw_vs_stg.price_conditions` | 130 | 130 | match |
| `raw_vs_stg.rbkp` | 13357 | 13357 | match |
| `raw_vs_stg.return` | 1481 | 1481 | match |
| `raw_vs_stg.runs` | 9 | 9 | match |
| `raw_vs_stg.stpo` | 994 | 994 | match |
| `raw_vs_stg.vbak` | 60903 | 60903 | match |
| `raw_vs_stg.vbap` | 118503 | 118503 | match |
| `raw_vs_stg.vbep` | 120782 | 120782 | match |
| `raw_vs_stg.vbrk` | 103260 | 103260 | match |
| `raw_vs_stg.vbrp` | 121557 | 121557 | match |
| `raw_vs_stg.vendor_payment` | 13088 | 13088 | match |
| `stg_vs_int.afko>production_orders` | 104518 | 104518 | match |
| `stg_vs_int.cost_posting` | 130074 | 130074 | match |
| `stg_vs_int.customer_payment` | 98359 | 98359 | match |
| `stg_vs_int.ekpo>po_lines` | 12797 | 12797 | match |
| `stg_vs_int.lips>delivery_items` | 121557 | 121557 | match |
| `stg_vs_int.mard>inventory_daily` | 938403 | 938403 | match |
| `stg_vs_int.vbap>sales_order_lines` | 118503 | 118503 | match |
| `stg_vs_int.vbrp>billing_items` | 121557 | 121557 | match |

</details>

These checks now run on every build as tests (section 3), so the result is not a one-off.

## 2. Accuracy: business logic

- **Scenario KPIs.** 81 values (9 scenarios x 9 headline KPIs: OTIF, on time, in full,
  stock-outs, supplier on time, revenue, gross margin, operational cost, days to pay) match an
  independent recalculation in DuckDB from the full CSV extract.
- **Join safety.** Every join that could multiply rows was checked against the full data:
  purchasing info records are unique per material; capacity-factor validity ranges never
  overlap (0 overlaps); every stock movement item has its header; every vendor payment,
  return and requisition finds its invoice, delivery and purchase order.
- **Edge cases** are pinned by dbt unit tests: OTIF (late, short, rejected, outside the data
  window, duplicate deliveries) and cost grouping (unknown types surface as "Other").

### Expected values for the new KPIs (independent DuckDB calculation)

Comparison window 2025-11 to 2026-10. **Confirmed:** the built `mart_scenario_comparison` matches all 27 values, and OTIF and margin vs BASE are unchanged by the new models.

| Scenario | Forecast accuracy (finished goods, 1 - WAPE) | Avg supplier days to pay | Returned qty |
|---|---|---|---|
| BASE | 0.2805 | 41.07 | 76 |
| B_BUF | 0.2805 | 41.07 | 76 |
| B_CAP | 0.2805 | 41.02 | 86 |
| B_EXP | 0.2805 | 40.97 | 85 |
| B_FC | 0.2828 | 40.46 | 86 |
| B_LT | 0.2805 | 41.56 | 66 |
| B_SS | 0.2805 | 41.11 | 83 |
| B_TERMS | 0.2805 | 41.07 | 76 |
| CORR_01 | 0.2601 | 41.34 | 95 |

## 3. Findings from the review and what was done

| Finding | Impact | Fix |
|---|---|---|
| 11 of 38 RAW tables never reached a mart (returns, credit memos, goods movements, forecast, vendor payments, requisitions, BOM, routing, exchange rates, document flow) | Data paid for but unusable; no forecast, payables or returns KPIs | 10 intermediate models and 10 marts; forecast accuracy, supplier days to pay and returns added to the scenario marts |
| Forecast covers components (dependent BOM demand) as well as finished goods | A naive accuracy is about -33 | Accuracy measured on finished goods only (`is_independent_demand`) |
| Info record joined on material only; 12 PO lines are ordered from another supplier | Wrong master lead time on those lines | Join on material and supplier |
| Cost-type grouping hard-coded in SQL | New cost types need a code change | Seed `cost_types` (reference data); relationships test fails on unmapped types |
| Marts had no fixed interface | A column change could silently break BI | Enforced contracts on all 27 marts (521 columns, typed and documented) |
| Raw load (load_raw) relied on Snowflake load history | Re-run would have duplicated RAW (not loaded by COPY) | File-level idempotent load (fixed in the previous review) |

## 4. Build result

`dbt build` (dev, 2026-12-03): 90 models, 2 seeds, 403 data tests, 2 unit tests. 487 pass, 10 warnings, 0 errors.
The warnings are the known source data-quality items. Each test warns up to 1.5x its known count and fails the build above it (baselines in `metadata/pipeline.yml`):

| Test | Rows | Fails above |
|---|---|---|
| LIPS delivered before goods issue | 293 | 440 |
| CUSTOMER_PAYMENT missing amount | 202 | 303 |
| AFRU negative values | 168 | 252 |
| VBRK due before billing | 168 | 252 |
| LIKP invalid time | 135 | 203 |
| PO lines with supplier S99 (not in the supplier master), all scenarios | 109 | 164 |
| MSEG zero quantity | 92 | 138 |
| RBKP duplicate invoice document | 37 | 56 |
| RBKP exact duplicate rows (removed downstream) | 37 | 56 |
| KNA1 duplicate customers | 3 | 5 |

## 5. Controls now in place

| Control | Where | Runs |
|---|---|---|
| RAW = staging row count, per table | `equal_row_count` test, generated from metadata | every build |
| Staging = marts counts and amounts, 19 checks | `tests/assert_layers_reconcile.sql` | every build |
| Monthly KPIs = facts; revenue = billing headers | singular tests | every build |
| Grain (unique key) of every model | `unique_combination` / `unique` | every build |
| Referential integrity facts -> dimensions | `relationships` | every build |
| Business rules (OTIF, cost groups) | dbt unit tests | CI |
| Data-quality flags (8 known issues) | `is_false` tests: warn up to 1.5x the known count, fail above | every build |
| Column names and types of marts | enforced contracts | every build |
| Layering, naming, docs, tests on every model | `scripts/check_project.py` | CI and before deploy |
| Generated files current (staging, mart docs, lineage) | `--check` modes of the generators | CI |
| RAW freshness (35 days) | `dbt source freshness` | prod deploy |
| Same dbt engine in dev, CI and prod | pinned `requirements.txt`; compile fails on any other version | every run |
