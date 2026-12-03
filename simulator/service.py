"""Order-to-cash transactions of the simulator (SAP-style).

Transaction codes (as in SAP): VA01 create sales order, VA02 cancel item,
VA03 display, VL01N create delivery, VL02N post goods issue, MIGO goods
receipt, MMBE stock overview. Every posting writes APP.EVENT_LOG.

The API is plain functions taking a `Db` (see db.py). Quantities are Decimal,
dates are datetime.date.
"""
from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from typing import Iterable

from . import rules

SCHEMA = "P01_NORDWERK.APP"   # fully qualified: a Streamlit session starts in the user's own database


def _d(value) -> date:
    return value if isinstance(value, date) and not isinstance(value, datetime) else \
        (value.date() if isinstance(value, datetime) else date.fromisoformat(str(value)))


def _now() -> str:
    return datetime.now(timezone.utc).replace(tzinfo=None).replace(microsecond=0).isoformat(sep=" ")


# ---- clock, master data, stock ------------------------------------------------

def sim_date(db) -> date:
    return _d(db.query(f"select sim_date from {SCHEMA}.SIM_CLOCK")[0]["sim_date"])


def advance_day(db, user: str, days: int = 1) -> date:
    if days < 1:
        raise ValueError("days must be at least 1")
    with db.transaction():
        new = sim_date(db) + timedelta(days=days)
        db.execute(f"update {SCHEMA}.SIM_CLOCK set sim_date = cast(? as date)", [new.isoformat()])
        _log(db, user, "ADVANCE_DAY", "CLOCK", new.isoformat(), f"+{days} day(s)")
    return new


def customers(db) -> list[dict]:
    return db.query(f"select * from {SCHEMA}.MD_CUSTOMER order by customer_id")


def materials(db) -> list[dict]:
    return db.query(f"select * from {SCHEMA}.MD_MATERIAL order by sku_id")


def stock_overview(db) -> list[dict]:
    return db.query(
        f"""select m.sku_id, m.material_description, m.material_type, s.on_hand_qty,
                   s.reserved_qty, s.available_qty
            from {SCHEMA}.MD_MATERIAL m
            left join {SCHEMA}.V_STOCK s on s.sku_id = m.sku_id
            order by m.sku_id""")


def _stock_position(db, sku_id: str) -> tuple[Decimal, Decimal]:
    """(on hand, available) for one SKU; zero if the SKU has no stock row."""
    rows = db.query(f"select on_hand_qty, available_qty from {SCHEMA}.V_STOCK where sku_id = ?", [sku_id])
    if not rows:
        return Decimal(0), Decimal(0)
    return Decimal(rows[0]["on_hand_qty"]), Decimal(rows[0]["available_qty"])


# ---- VA01 create sales order ----------------------------------------------------

def plan_order(db, customer_id: str, lines: Iterable[dict], promise_buffer_days: int = 0,
               order_date: date | None = None) -> list[rules.LinePlan]:
    """Availability check for an order proposal. Reads only; nothing is posted.

    `lines`: dicts with sku_id, qty, requested_date. Lines for the same SKU share
    the available stock in the order they are given.
    """
    order_date = order_date or sim_date(db)
    cust = db.query(f"select * from {SCHEMA}.MD_CUSTOMER where customer_id = ?", [customer_id])
    if not cust:
        raise ValueError(f"unknown customer {customer_id}")
    cust = cust[0]
    plans, used = [], {}
    for ln in lines:
        mat = db.query(f"select * from {SCHEMA}.MD_MATERIAL where sku_id = ?", [ln["sku_id"]])
        if not mat:
            raise ValueError(f"material {ln['sku_id']} is not sellable or unknown")
        mat = mat[0]
        _, avail = _stock_position(db, ln["sku_id"])
        avail -= used.get(ln["sku_id"], Decimal(0))
        plan = rules.plan_line(
            sku_id=ln["sku_id"], qty=Decimal(str(ln["qty"])), requested_date=_d(ln["requested_date"]),
            order_date=order_date, available_qty=avail,
            list_price=Decimal(str(mat["list_price_eur"])), discount_pct=Decimal(str(cust["discount_pct"] or 0)),
            planned_lead_time_days=int(mat["planned_lead_time_days"] or 0),
            safety_days=int(mat["safety_days"]), carrier_days=int(cust["carrier_days_base"] or 0),
            promise_buffer_days=promise_buffer_days)
        used[ln["sku_id"]] = used.get(ln["sku_id"], Decimal(0)) + plan.stock_qty
        plans.append(plan)
    return plans


def create_order(db, customer_id: str, order_type: str, lines: list[dict], user: str,
                 reject_late: bool = False, promise_buffer_days: int = 0) -> dict:
    """VA01. Re-runs the availability check inside the transaction, then posts.

    reject_late=True: the customer refuses any part that cannot ship by the
    requested date (reason DATE_NOT_ACCEPTABLE, quantity booked as lost).
    """
    if order_type not in rules.ORDER_TYPES:
        raise ValueError(f"order type must be one of {sorted(rules.ORDER_TYPES)}")
    if not lines:
        raise ValueError("an order needs at least one item")
    with db.transaction():
        today = sim_date(db)
        plans = plan_order(db, customer_id, lines, promise_buffer_days, today)
        so = db.nextval(f"{SCHEMA}.SEQ_SALES_ORDER")
        db.execute(
            f"""insert into {SCHEMA}.ORDER_HEADER (sales_order, order_date, customer_id, order_type,
                 rush_flag, n_items, status, created_by, created_at)
                values (?, cast(? as date), ?, ?, ?, ?, 'OPEN', ?, cast(? as timestamp))""",
            [so, today.isoformat(), customer_id, order_type, 1 if order_type == "RO" else 0,
             len(plans), user, _now()])
        confirmed_any = False
        for idx, plan in enumerate(plans, start=1):
            item, lost, reason = idx * 10, Decimal(0), None
            if reject_late and plan.late_days > 0:
                plan, lost = rules.apply_rejection(plan)
                reason = rules.REJECT_REASON
            db.execute(
                f"""insert into {SCHEMA}.ORDER_ITEM (sales_order, item, sku_id, qty, net_price_eur,
                     requested_date, offered_promise_date, rejection_reason, lost_qty)
                    values (?, ?, ?, ?, ?, cast(? as date), cast(? as date), ?, ?)""",
                [so, item, plan.sku_id, plan.qty, plan.net_price_eur, plan.requested_date.isoformat(),
                 plan.promise_date.isoformat() if plan.promise_date else None, reason, lost])
            for s in plan.schedule:
                confirmed_any = True
                db.execute(
                    f"""insert into {SCHEMA}.ORDER_SCHEDULE (sales_order, item, sched_line, confirmed_qty,
                         confirmed_date, created_on, atp_basis, delivered_qty, cancel_qty, cancel_date)
                        values (?, ?, ?, ?, cast(? as date), cast(? as date), ?, 0, 0, null)""",
                    [so, item, s.sched_line, s.qty, s.date.isoformat(), today.isoformat(), s.atp_basis])
        if not confirmed_any:
            db.execute(f"update {SCHEMA}.ORDER_HEADER set status = 'CANCELLED' where sales_order = ?", [so])
        _log(db, user, "CREATE_ORDER", "SALES_ORDER", str(so),
             f"customer {customer_id}, {len(plans)} item(s), reject_late={reject_late}")
    return {"sales_order": so, "plans": plans}


# ---- VA03 display, VA02 cancel -----------------------------------------------------

def list_orders(db, limit: int = 100) -> list[dict]:
    return db.query(
        f"""select h.sales_order, h.order_date, h.customer_id, h.order_type, h.status, h.n_items,
                   h.created_by, coalesce(sum(i.qty * i.net_price_eur), 0) as order_value_eur
            from {SCHEMA}.ORDER_HEADER h
            left join {SCHEMA}.ORDER_ITEM i on i.sales_order = h.sales_order
            group by h.sales_order, h.order_date, h.customer_id, h.order_type, h.status, h.n_items, h.created_by
            order by h.sales_order desc limit {int(limit)}""")


def get_order(db, sales_order: int) -> dict:
    head = db.query(f"select * from {SCHEMA}.ORDER_HEADER where sales_order = ?", [sales_order])
    if not head:
        raise ValueError(f"sales order {sales_order} not found")
    return {
        "header": head[0],
        "lines": db.query(f"select * from {SCHEMA}.V_ORDER_LINES where sales_order = ? order by item, sched_line",
                          [sales_order]),
        "deliveries": db.query(
            f"""select d.delivery, d.status, d.goods_issue_date, i.item, i.sku_id, i.qty, i.promise_date,
                       i.delivered_date, i.delay_days
                from {SCHEMA}.DELIVERY_HEADER d join {SCHEMA}.DELIVERY_ITEM i on i.delivery = d.delivery
                where d.sales_order = ? order by d.delivery, i.item""", [sales_order]),
    }


def cancel_item(db, sales_order: int, item: int, user: str) -> None:
    """VA02: cancel what is still open on an item (delivered quantity stays)."""
    with db.transaction():
        rows = db.query(
            f"""select sched_line, confirmed_qty, delivered_qty, cancel_qty from {SCHEMA}.ORDER_SCHEDULE
                where sales_order = ? and item = ?""", [sales_order, item])
        open_total = sum((Decimal(r["confirmed_qty"]) - Decimal(r["delivered_qty"]) - Decimal(r["cancel_qty"])
                          for r in rows), Decimal(0))
        if open_total <= 0:
            raise ValueError("nothing open to cancel on this item")
        db.execute(
            f"""update {SCHEMA}.ORDER_SCHEDULE
                set cancel_qty = confirmed_qty - delivered_qty, cancel_date = cast(? as date)
                where sales_order = ? and item = ?""", [sim_date(db).isoformat(), sales_order, item])
        db.execute(f"update {SCHEMA}.ORDER_ITEM set lost_qty = lost_qty + ?, rejection_reason = ? "
                   "where sales_order = ? and item = ?", [open_total, "CANCELLED_BY_USER", sales_order, item])
        _refresh_status(db, sales_order)
        _log(db, user, "CANCEL_ITEM", "SALES_ORDER", f"{sales_order}/{item}", f"qty {open_total}")


def _refresh_status(db, sales_order: int) -> None:
    r = db.query(
        f"""select count(*) as n, coalesce(sum(confirmed_qty - delivered_qty - cancel_qty), 0) as open_qty,
                   coalesce(sum(delivered_qty), 0) as delivered_qty
            from {SCHEMA}.ORDER_SCHEDULE where sales_order = ?""", [sales_order])[0]
    if r["n"] and Decimal(r["open_qty"]) > 0:
        status = "OPEN"
    elif Decimal(r["delivered_qty"]) > 0:
        status = "COMPLETED"
    else:
        status = "CANCELLED"
    db.execute(f"update {SCHEMA}.ORDER_HEADER set status = ? where sales_order = ?", [status, sales_order])


# ---- VL01N delivery, VL02N goods issue ------------------------------------------------

def create_delivery(db, sales_order: int, user: str) -> int:
    """VL01N: pick everything that can be delivered now (stock lines first)."""
    with db.transaction():
        today = sim_date(db)
        cust = db.query(f"select customer_id, status from {SCHEMA}.ORDER_HEADER where sales_order = ?", [sales_order])
        if not cust:
            raise ValueError(f"sales order {sales_order} not found")
        if cust[0]["status"] != "OPEN":
            raise ValueError(f"sales order {sales_order} is {cust[0]['status']}, nothing to deliver")
        open_lines = db.query(
            f"""select l.item, l.sched_line, l.sku_id, l.atp_basis, l.confirmed_date,
                       l.open_qty - coalesce(p.picked_qty, 0) as open_qty
                from {SCHEMA}.V_ORDER_LINES l
                left join (select di.so_item as item, di.sched_line, sum(di.qty) as picked_qty
                           from {SCHEMA}.DELIVERY_ITEM di join {SCHEMA}.DELIVERY_HEADER dh on dh.delivery = di.delivery
                           where di.sales_order = ? and dh.status = 'CREATED' group by di.so_item, di.sched_line) p
                  on p.item = l.item and p.sched_line = l.sched_line
                where l.sales_order = ? and l.sched_line is not null
                order by case l.atp_basis when 'STOCK' then 0 else 1 end, l.item, l.sched_line""",
            [sales_order, sales_order])
        # on hand and what is not reserved for other stock lines
        free, on_hand = {}, {}
        picks = []
        for ln in open_lines:
            qty_open = Decimal(ln["open_qty"])
            if qty_open <= 0:
                continue
            sku = ln["sku_id"]
            if sku not in on_hand:
                oh, av = _stock_position(db, sku)
                on_hand[sku], free[sku] = oh, av
            cap = on_hand[sku] if ln["atp_basis"] == rules.STOCK else free[sku]
            qty = min(qty_open, max(cap, Decimal(0)))
            if qty <= 0:
                continue
            on_hand[sku] -= qty
            if ln["atp_basis"] != rules.STOCK:
                free[sku] -= qty
            picks.append((ln, qty))
        if not picks:
            raise ValueError("nothing can be delivered yet (no stock for the open lines)")
        delivery = db.nextval(f"{SCHEMA}.SEQ_DELIVERY")
        db.execute(
            f"""insert into {SCHEMA}.DELIVERY_HEADER (delivery, sales_order, customer_id, created_on, goods_issue_date,
                 status, created_by, created_at) values (?, ?, ?, cast(? as date), null, 'CREATED', ?, cast(? as timestamp))""",
            [delivery, sales_order, cust[0]["customer_id"], today.isoformat(), user, _now()])
        for n, (ln, qty) in enumerate(picks, start=1):
            db.execute(
                f"""insert into {SCHEMA}.DELIVERY_ITEM (delivery, item, sales_order, so_item, sched_line, sku_id, qty,
                     promise_date, delivered_date, delay_days) values (?, ?, ?, ?, ?, ?, ?, cast(? as date), null, null)""",
                [delivery, n * 10, sales_order, ln["item"], ln["sched_line"], ln["sku_id"], qty,
                 _d(ln["confirmed_date"]).isoformat()])
        _log(db, user, "CREATE_DELIVERY", "DELIVERY", str(delivery), f"order {sales_order}, {len(picks)} item(s)")
    return delivery


def post_goods_issue(db, delivery: int, user: str) -> int:
    """VL02N: post goods issue. Stock goes down, schedule lines become delivered."""
    with db.transaction():
        today = sim_date(db)
        head = db.query(f"select * from {SCHEMA}.DELIVERY_HEADER where delivery = ?", [delivery])
        if not head:
            raise ValueError(f"delivery {delivery} not found")
        if head[0]["status"] != "CREATED":
            raise ValueError(f"delivery {delivery} is already {head[0]['status']}")
        items = db.query(f"select * from {SCHEMA}.DELIVERY_ITEM where delivery = ? order by item", [delivery])
        per_sku = {}
        for it in items:
            per_sku[it["sku_id"]] = per_sku.get(it["sku_id"], Decimal(0)) + Decimal(it["qty"])
        for sku, qty in per_sku.items():
            oh, _ = _stock_position(db, sku)
            if oh < qty:
                raise ValueError(f"not enough stock of {sku}: on hand {oh}, needed {qty}")
        mat_doc = db.nextval(f"{SCHEMA}.SEQ_MAT_DOC")
        for sku, qty in per_sku.items():
            db.execute(f"update {SCHEMA}.STOCK set on_hand_qty = on_hand_qty - ?, updated_at = cast(? as timestamp) "
                       "where sku_id = ?", [qty, _now(), sku])
            db.execute(
                f"""insert into {SCHEMA}.GOODS_MOVEMENT (mat_doc, sku_id, movement_type, qty_signed, posting_date,
                     ref_doc_type, ref_doc, created_by, created_at)
                    values (?, ?, 601, ?, cast(? as date), 'DELIVERY', ?, ?, cast(? as timestamp))""",
                [mat_doc, sku, -qty, today.isoformat(), str(delivery), user, _now()])
        for it in items:
            late = rules.delay_days(_d(it["promise_date"]), today)
            db.execute(f"update {SCHEMA}.DELIVERY_ITEM set delivered_date = cast(? as date), delay_days = ? "
                       "where delivery = ? and item = ?", [today.isoformat(), late, delivery, it["item"]])
            db.execute(f"update {SCHEMA}.ORDER_SCHEDULE set delivered_qty = delivered_qty + ? "
                       "where sales_order = ? and item = ? and sched_line = ?",
                       [it["qty"], it["sales_order"], it["so_item"], it["sched_line"]])
        db.execute(f"update {SCHEMA}.DELIVERY_HEADER set status = 'ISSUED', goods_issue_date = cast(? as date) "
                   "where delivery = ?", [today.isoformat(), delivery])
        _refresh_status(db, head[0]["sales_order"])
        _log(db, user, "GOODS_ISSUE", "DELIVERY", str(delivery), f"mat doc {mat_doc}")
    return mat_doc


def list_open_deliveries(db) -> list[dict]:
    return db.query(
        f"""select d.delivery, d.sales_order, d.customer_id, d.created_on, d.status,
                   count(*) as n_items, sum(i.qty) as qty
            from {SCHEMA}.DELIVERY_HEADER d join {SCHEMA}.DELIVERY_ITEM i on i.delivery = d.delivery
            where d.status = 'CREATED' group by d.delivery, d.sales_order, d.customer_id, d.created_on, d.status
            order by d.delivery""")


# ---- MIGO goods receipt -----------------------------------------------------------------

def goods_receipt(db, sku_id: str, qty: Decimal, user: str) -> int:
    """MIGO 101: book received goods into stock (what replenishment lines wait for)."""
    qty = Decimal(str(qty))
    if qty <= 0:
        raise ValueError("quantity must be positive")
    if not db.query(f"select 1 as x from {SCHEMA}.MD_MATERIAL where sku_id = ?", [sku_id]):
        raise ValueError(f"unknown or non-sellable material {sku_id}")
    with db.transaction():
        today = sim_date(db)
        if db.query(f"select 1 as x from {SCHEMA}.STOCK where sku_id = ?", [sku_id]):
            db.execute(f"update {SCHEMA}.STOCK set on_hand_qty = on_hand_qty + ?, updated_at = cast(? as timestamp) "
                       "where sku_id = ?", [qty, _now(), sku_id])
        else:
            db.execute(f"insert into {SCHEMA}.STOCK (sku_id, on_hand_qty, updated_at) values (?, ?, cast(? as timestamp))",
                       [sku_id, qty, _now()])
        mat_doc = db.nextval(f"{SCHEMA}.SEQ_MAT_DOC")
        db.execute(
            f"""insert into {SCHEMA}.GOODS_MOVEMENT (mat_doc, sku_id, movement_type, qty_signed, posting_date,
                 ref_doc_type, ref_doc, created_by, created_at)
                values (?, ?, 101, ?, cast(? as date), 'MANUAL', null, ?, cast(? as timestamp))""",
            [mat_doc, sku_id, qty, today.isoformat(), user, _now()])
        _log(db, user, "GOODS_RECEIPT", "MAT_DOC", str(mat_doc), f"{sku_id} +{qty}")
    return mat_doc


# ---- audit log ----------------------------------------------------------------------------

def _log(db, user: str, action: str, doc_type: str, doc_id: str, detail: str) -> None:
    db.execute(
        f"""insert into {SCHEMA}.EVENT_LOG (event_id, event_ts, sim_date, user_id, action, doc_type, doc_id, detail)
            select ?, cast(? as timestamp), sim_date, ?, ?, ?, ?, ? from {SCHEMA}.SIM_CLOCK""",
        [db.nextval(f"{SCHEMA}.SEQ_EVENT"), _now(), user, action, doc_type, doc_id, detail])


def event_log(db, limit: int = 100) -> list[dict]:
    return db.query(f"select * from {SCHEMA}.EVENT_LOG order by event_id desc limit {int(limit)}")
