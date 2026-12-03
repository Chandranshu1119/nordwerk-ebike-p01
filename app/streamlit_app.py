"""Nordwerk order simulator: a small SAP-style front end (Streamlit).

Runs in Snowflake (Streamlit in Snowflake) or locally against the same schema:
  SNOWFLAKE_ACCOUNT=... SNOWFLAKE_USER=... streamlit run app/streamlit_app.py
All business logic lives in simulator/service.py; this file only draws screens.
"""
from __future__ import annotations

import os
import sys
from datetime import timedelta
from decimal import Decimal
from pathlib import Path

import pandas as pd
import streamlit as st

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from simulator import rules, service as svc  # noqa: E402
from simulator.db import SnowflakeConnectorDb, SnowparkDb  # noqa: E402

st.set_page_config(page_title="Nordwerk order simulator", layout="wide")

st.markdown(
    """
<style>
.shell {background:#354a5f;color:#fff;padding:.55rem 1rem;border-radius:4px;display:flex;gap:2rem;align-items:baseline}
.shell b {font-size:1.05rem}
.shell span {opacity:.85;font-size:.9rem}
.doc {font-family:ui-monospace,Menlo,monospace;font-weight:600}
div[data-testid="stMetricValue"] {font-size:1.3rem}
</style>
""",
    unsafe_allow_html=True,
)

SCREENS = {
    "VA01": "Create sales order",
    "VA03": "Display / change sales orders",
    "VL01N": "Deliveries and goods issue",
    "MMBE": "Stock overview",
    "MIGO": "Goods receipt",
    "LOG": "Event log and clock",
}


@st.cache_resource
def get_db():
    try:
        from snowflake.snowpark.context import get_active_session
        session = get_active_session()
    except Exception:
        session = None
    if session is not None:                                  # Streamlit in Snowflake
        return SnowparkDb(session)
    return SnowflakeConnectorDb.connect(                     # local run
        account=os.environ["SNOWFLAKE_ACCOUNT"], user=os.environ["SNOWFLAKE_USER"],
        authenticator=os.environ.get("SNOWFLAKE_AUTHENTICATOR", "externalbrowser"),
        role=os.environ.get("SNOWFLAKE_ROLE", "CLAUDE_ROLE"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE", "P01_TRANSFORM_WH"),
        database="P01_NORDWERK", schema="APP")


def frame(rows) -> pd.DataFrame:
    df = pd.DataFrame(rows)
    for c in df.columns:
        if df[c].map(lambda v: isinstance(v, Decimal)).any():
            df[c] = df[c].astype(float)
    return df


def fail(e: Exception):
    st.error(str(e))


def done(message: str):
    """Show a success message on the next run (st.rerun would erase it)."""
    st.session_state["flash"] = message
    st.rerun()


db = get_db()
user = db.query("select current_user() as u")[0]["u"]
today = svc.sim_date(db)

st.markdown(
    f'<div class="shell"><b>Nordwerk order simulator</b><span>Simulation date {today:%d.%m.%Y}</span>'
    f"<span>User {user}</span></div>", unsafe_allow_html=True)

def _jump():
    c = st.session_state.tcode_in.strip().upper()
    if c in SCREENS:
        st.session_state.screen = c


def _menu_changed():
    st.session_state.tcode_in = st.session_state.screen


st.session_state.setdefault("screen", "VA01")
st.session_state.setdefault("tcode_in", st.session_state.screen)
left, right = st.columns([1, 4])
with left:
    st.text_input("Transaction", key="tcode_in", on_change=_jump, help="VA01, VA03, VL01N, MMBE, MIGO, LOG")
    choice = st.radio("Menu", list(SCREENS), key="screen", on_change=_menu_changed,
                      format_func=lambda k: f"{k}  {SCREENS[k]}", label_visibility="collapsed")
with right:
    st.subheader(f"{choice}  {SCREENS[choice]}")
    if "flash" in st.session_state:
        st.success(st.session_state.pop("flash"))

    # ---------------------------------------------------------------- VA01
    if choice == "VA01":
        customers, mats = svc.customers(db), svc.materials(db)
        c1, c2, c3 = st.columns([3, 2, 2])
        cust = c1.selectbox("Sold-to party", [c["customer_id"] for c in customers],
                            format_func=lambda i: next(f"{c['customer_id']}  {c['customer_name']}" for c in customers if c["customer_id"] == i))
        otype = c2.selectbox("Order type", list(rules.ORDER_TYPES), format_func=lambda k: f"{k}  {rules.ORDER_TYPES[k]}")
        reject = c3.checkbox("Customer rejects late dates", help="Parts that cannot ship by the requested date are lost.")
        grid = st.data_editor(
            pd.DataFrame({"sku_id": [mats[0]["sku_id"]], "qty": [1], "requested_date": [today + timedelta(days=14)]}),
            num_rows="dynamic", key="va01_grid",
            column_config={"sku_id": st.column_config.SelectboxColumn("Material", options=[m["sku_id"] for m in mats], required=True),
                           "qty": st.column_config.NumberColumn("Quantity", min_value=1, step=1, required=True),
                           "requested_date": st.column_config.DateColumn("Requested date", min_value=today, required=True)})
        lines = [{"sku_id": r.sku_id, "qty": int(r.qty), "requested_date": r.requested_date}
                 for r in grid.itertuples() if pd.notna(r.sku_id) and pd.notna(r.qty) and pd.notna(r.requested_date)]
        b1, b2, _ = st.columns([1, 1, 4])
        if b1.button("Check availability") and lines:
            try:
                plans = svc.plan_order(db, cust, lines)
                st.dataframe(frame([{"Material": p.sku_id, "Qty": p.qty, "Net price": p.net_price_eur,
                                     "Requested": p.requested_date,
                                     "From stock": p.stock_qty, "Replenish": p.replenish_qty,
                                     "Promise date": p.promise_date, "Late (days)": p.late_days} for p in plans]),
                             hide_index=True)
            except Exception as e:  # noqa: BLE001
                fail(e)
        if b2.button("Save order", type="primary") and lines:
            try:
                res = svc.create_order(db, cust, otype, lines, user, reject_late=reject)
                st.success(f"Standard order {res['sales_order']} has been saved.")
            except Exception as e:  # noqa: BLE001
                fail(e)

    # ---------------------------------------------------------------- VA03
    elif choice == "VA03":
        orders = svc.list_orders(db, 200)
        if not orders:
            st.info("No orders yet. Create one in VA01.")
        else:
            st.dataframe(frame(orders), hide_index=True)
            so = st.selectbox("Sales order", [o["sales_order"] for o in orders])
            o = svc.get_order(db, so)
            h = o["header"]
            m1, m2, m3, m4 = st.columns(4)
            m1.metric("Status", h["status"]); m2.metric("Customer", h["customer_id"])
            m3.metric("Order date", f"{h['order_date']:%d.%m.%Y}"); m4.metric("Type", h["order_type"])
            st.caption("Schedule lines (what is confirmed, from stock or replenishment)")
            st.dataframe(frame(o["lines"]), hide_index=True)
            if o["deliveries"]:
                st.caption("Deliveries")
                st.dataframe(frame(o["deliveries"]), hide_index=True)
            items = sorted({l["item"] for l in o["lines"]})
            ci1, ci2 = st.columns([1, 5])
            item = ci1.selectbox("Item", items)
            if ci2.button("Cancel open quantity of this item"):
                try:
                    svc.cancel_item(db, so, item, user); done(f"Item {item} cancelled.")
                except Exception as e:  # noqa: BLE001
                    fail(e)

    # ---------------------------------------------------------------- VL01N
    elif choice == "VL01N":
        open_orders = [o for o in svc.list_orders(db, 200) if o["status"] == "OPEN"]
        a, b = st.columns(2)
        with a:
            st.caption("1. Create delivery (picks what is deliverable now)")
            if open_orders:
                so = st.selectbox("Open sales order", [o["sales_order"] for o in open_orders])
                if st.button("Create delivery"):
                    try:
                        done(f"Delivery {svc.create_delivery(db, so, user)} created.")
                    except Exception as e:  # noqa: BLE001
                        fail(e)
            else:
                st.info("No open orders.")
        with b:
            st.caption("2. Post goods issue (stock goes down, order line is delivered)")
            dels = svc.list_open_deliveries(db)
            if dels:
                st.dataframe(frame(dels), hide_index=True)
                d = st.selectbox("Delivery", [x["delivery"] for x in dels])
                if st.button("Post goods issue", type="primary"):
                    try:
                        done(f"Goods issue posted, material document {svc.post_goods_issue(db, d, user)}.")
                    except Exception as e:  # noqa: BLE001
                        fail(e)
            else:
                st.info("No deliveries waiting for goods issue.")

    # ---------------------------------------------------------------- MMBE
    elif choice == "MMBE":
        df = frame(svc.stock_overview(db))
        q = st.text_input("Filter material")
        if q:
            df = df[df["sku_id"].str.contains(q, case=False) | df["material_description"].str.contains(q, case=False, na=False)]
        st.dataframe(df, hide_index=True)
        st.caption("Reserved = confirmed from stock and not yet delivered. Available = on hand - reserved.")

    # ---------------------------------------------------------------- MIGO
    elif choice == "MIGO":
        mats = svc.materials(db)
        sku = st.selectbox("Material", [m["sku_id"] for m in mats])
        qty = st.number_input("Quantity received", min_value=1, value=10, step=1)
        if st.button("Post goods receipt", type="primary"):
            try:
                done(f"Material document {svc.goods_receipt(db, sku, Decimal(qty), user)} posted (movement 101).")
            except Exception as e:  # noqa: BLE001
                fail(e)

    # ---------------------------------------------------------------- LOG
    else:
        n = st.number_input("Days to advance", min_value=1, value=1, step=1)
        if st.button("Advance simulation date"):
            done(f"Simulation date is now {svc.advance_day(db, user, int(n)):%d.%m.%Y}.")
        st.dataframe(frame(svc.event_log(db, 200)), hide_index=True)
