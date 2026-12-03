# Order simulator (SAP-style)

A small order-to-cash system on top of the P01 data: create sales orders with an availability check, deliver them, post goods issue and receipts, and watch stock and service levels change. It is the live, transactional side of the project; everything in RAW and `PROD_*` stays read-only history.

## What it does

| Transaction | Screen | What happens |
|---|---|---|
| `VA01` | Create sales order | Pick a dealer and materials. The availability check (ATP) splits each line into a **STOCK** schedule line (shipped from unreserved stock) and a **REPLENISH** line (after planned lead time + safety days + carrier days). Price = current list price less the dealer discount. The customer may reject dates later than requested (`DATE_NOT_ACCEPTABLE`, quantity booked as lost). |
| `VA03` | Display / change | Orders, schedule lines, deliveries. Cancel the open quantity of an item. |
| `VL01N` | Deliveries | Create a delivery (stock lines first, replenish lines only when free stock exists), then post goods issue: stock goes down, movement 601, delay vs promise is recorded. |
| `MMBE` | Stock overview | On hand, reserved (confirmed from stock, not yet delivered), available. |
| `MIGO` | Goods receipt | Book goods in (movement 101); waiting replenish lines become deliverable. |
| `LOG` | Event log and clock | Every posting with user and simulation date; advance the simulation date. |

Rules live in `simulator/rules.py` (pure functions) and are calibrated to the simulated history: stock-based promises ship the next day plus carrier time, replenishment waits for lead time and safety days. They are simulator rules, not a copy of the generator.

## How it connects to the data

```
PROD_MARTS.dim_customer / dim_material  -> APP.MD_CUSTOMER / APP.MD_MATERIAL   (master data, read-only views)
PROD_STAGING.stg_mard_snapshot (BASE)   -> APP.STOCK                           (opening stock, last snapshot)
APP.ORDER_* DELIVERY_* GOODS_MOVEMENT   <- the app writes here (SAP-like VBAK/VBAP/VBEP, LIKP/LIPS, MKPF/MSEG)
APP.V_STOCK, APP.V_ORDER_LINES          -> live views (Power BI DirectQuery later)
```

The simulation date starts one day after the last BASE snapshot (2026-11-01). Document numbers start above the history (sales orders 1000100000, deliveries 8000100000), so live and historical documents never collide. The app never writes to RAW or `PROD_*`.

## Layout

| Path | Purpose |
|---|---|
| `ops/snowflake/03_app.sql` | Schema `APP`: tables, sequences, views, master-data views, opening stock |
| `ops/snowflake/04_app_reset.sql` | Reset all simulator transactions to the opening position |
| `simulator/rules.py` | Pure business rules (ATP split, promise dates, price, rejection) |
| `simulator/service.py` | Transactions (create order, delivery, goods issue/receipt, cancel, log) |
| `simulator/db.py` | Adapters: Snowpark (Streamlit in Snowflake), Snowflake connector, DuckDB (tests) |
| `app/streamlit_app.py` | The screens |
| `app/snowsight_bundle.py` | Generated single-file version for pasting into Snowsight |
| `tests/simulator/` | 31 tests: rules, transactions on DuckDB (same DDL as Snowflake), headless UI |

## Run it

1. Once, as `CLAUDE_ROLE`: run `ops/snowflake/03_app.sql`.
2. In Snowflake (Streamlit in Snowflake), from the repo root: `snow streamlit deploy --replace` (uses `snowflake.yml`).
   Locally instead: `pip install -r requirements-dev.txt snowflake-connector-python`, then
   `SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... streamlit run app/streamlit_app.py` (browser sign-in).
   Without the CLI: Snowsight -> Streamlit -> + Streamlit App, then paste `app/snowsight_bundle.py` (the whole app in one file; regenerate with `python scripts/bundle_streamlit.py > app/snowsight_bundle.py`, a test fails if it is stale).
3. Tests, no Snowflake needed: `python -m pytest`.

## Known limits

- Single warehouse and plant, no credit check, no pricing procedure beyond list price and dealer discount.
- Replenishment is not linked to purchase orders: goods arrive through `MIGO`. Linking to the open POs of the history is the next step.
- The app runs with its owner's rights (`CLAUDE_ROLE`). A dedicated write role with insert/update on `APP` only is the right setup before sharing the app.
- Live data is not yet in the dbt marts or Power BI; `APP.V_ORDER_LINES` and `APP.V_STOCK` are the interface for that.
