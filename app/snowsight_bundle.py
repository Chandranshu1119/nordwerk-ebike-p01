import sys, types
_pkg = types.ModuleType('simulator'); _pkg.__path__ = []; sys.modules['simulator'] = _pkg
def _load(name, src):
    m = types.ModuleType('simulator.' + name); m.__package__ = 'simulator'
    sys.modules['simulator.' + name] = m; setattr(_pkg, name, m); exec(src, m.__dict__)
_load('rules', r'''from __future__ import annotations
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal
STOCK = 'STOCK'
REPLENISH = 'REPLENISH'
REJECT_REASON = 'DATE_NOT_ACCEPTABLE'
ORDER_TYPES = {'OR': 'Standard order', 'RO': 'Rush order', 'ZSP': 'Spare-parts web order'}

@dataclass(frozen=True)
class Scheduled:
    sched_line: int
    qty: Decimal
    date: date
    atp_basis: str

@dataclass(frozen=True)
class LinePlan:
    sku_id: str
    qty: Decimal
    net_price_eur: Decimal
    requested_date: date
    schedule: tuple
    promise_date: date | None
    late_days: int

    @property
    def stock_qty(self) -> Decimal:
        return sum((s.qty for s in self.schedule if s.atp_basis == STOCK), Decimal(0))

    @property
    def replenish_qty(self) -> Decimal:
        return sum((s.qty for s in self.schedule if s.atp_basis == REPLENISH), Decimal(0))

def net_price(list_price: Decimal, discount_pct: Decimal) -> Decimal:
    return (Decimal(list_price) * (Decimal(1) - Decimal(discount_pct))).quantize(Decimal('0.01'))

def earliest_from_stock(order_date: date, carrier_days: int) -> date:
    return order_date + timedelta(days=1 + int(carrier_days))

def earliest_from_replenishment(order_date: date, planned_lead_time_days: int, safety_days: int, promise_buffer_days: int, carrier_days: int) -> date:
    return order_date + timedelta(days=int(planned_lead_time_days) + int(safety_days) + int(promise_buffer_days) + int(carrier_days))

def split_by_availability(qty: Decimal, available: Decimal) -> tuple[Decimal, Decimal]:
    qty, available = (Decimal(qty), max(Decimal(available), Decimal(0)))
    from_stock = min(qty, available)
    return (from_stock, qty - from_stock)

def plan_line(*, sku_id: str, qty: Decimal, requested_date: date, order_date: date, available_qty: Decimal, list_price: Decimal, discount_pct: Decimal, planned_lead_time_days: int, safety_days: int, carrier_days: int, promise_buffer_days: int=0) -> LinePlan:
    qty = Decimal(qty)
    if qty <= 0:
        raise ValueError('quantity must be positive')
    if requested_date < order_date:
        raise ValueError('requested date is before the order date')
    from_stock, to_replenish = split_by_availability(qty, available_qty)
    schedule, n = ([], 0)
    if from_stock > 0:
        n += 1
        d = max(requested_date, earliest_from_stock(order_date, carrier_days))
        schedule.append(Scheduled(n, from_stock, d, STOCK))
    if to_replenish > 0:
        n += 1
        d = max(requested_date, earliest_from_replenishment(order_date, planned_lead_time_days, safety_days, promise_buffer_days, carrier_days))
        schedule.append(Scheduled(n, to_replenish, d, REPLENISH))
    promise = max((s.date for s in schedule))
    return LinePlan(sku_id, qty, net_price(list_price, discount_pct), requested_date, tuple(schedule), promise, max((promise - requested_date).days, 0))

def apply_rejection(plan: LinePlan) -> tuple[LinePlan, Decimal]:
    keep = tuple((s for s in plan.schedule if s.date <= plan.requested_date))
    lost = sum((s.qty for s in plan.schedule if s.date > plan.requested_date), Decimal(0))
    promise = max((s.date for s in keep), default=None)
    return (LinePlan(plan.sku_id, plan.qty, plan.net_price_eur, plan.requested_date, keep, promise, 0), lost)

def delay_days(promise_date: date, delivered_date: date) -> int:
    return (delivered_date - promise_date).days''')
_load('db', r'''from __future__ import annotations
from contextlib import contextmanager
from typing import Any, Iterable, Protocol

class Db(Protocol):

    def query(self, sql: str, params: Iterable[Any]=()) -> list[dict]:
        ...

    def execute(self, sql: str, params: Iterable[Any]=()) -> None:
        ...

    def nextval(self, sequence: str) -> int:
        ...

    def transaction(self):
        ...

def _lower(row: dict) -> dict:
    return {k.lower(): v for k, v in row.items()}

class SnowflakeConnectorDb:

    def __init__(self, conn):
        self.conn = conn

    @classmethod
    def connect(cls, **kwargs):
        import snowflake.connector
        snowflake.connector.paramstyle = 'qmark'
        return cls(snowflake.connector.connect(**kwargs))

    def query(self, sql, params=()):
        cur = self.conn.cursor()
        try:
            cur.execute(sql, list(params))
            cols = [c[0].lower() for c in cur.description]
            return [dict(zip(cols, r)) for r in cur.fetchall()]
        finally:
            cur.close()

    def execute(self, sql, params=()):
        cur = self.conn.cursor()
        try:
            cur.execute(sql, list(params))
        finally:
            cur.close()

    def nextval(self, sequence):
        return int(self.query(f'select {sequence}.nextval as n')[0]['n'])

    @contextmanager
    def transaction(self):
        self.execute('begin')
        try:
            yield
        except Exception:
            self.execute('rollback')
            raise
        else:
            self.execute('commit')

class SnowparkDb:

    def __init__(self, session):
        self.session = session

    def query(self, sql, params=()):
        rows = self.session.sql(sql, params=list(params)).collect()
        return [_lower(r.as_dict()) for r in rows]

    def execute(self, sql, params=()):
        self.session.sql(sql, params=list(params)).collect()

    def nextval(self, sequence):
        return int(self.query(f'select {sequence}.nextval as n')[0]['n'])

    @contextmanager
    def transaction(self):
        self.execute('begin')
        try:
            yield
        except Exception:
            self.execute('rollback')
            raise
        else:
            self.execute('commit')

class DuckDb:

    def __init__(self, con):
        self.con = con

    def query(self, sql, params=()):
        cur = self.con.execute(sql, list(params))
        cols = [c[0].lower() for c in cur.description]
        return [dict(zip(cols, r)) for r in cur.fetchall()]

    def execute(self, sql, params=()):
        self.con.execute(sql, list(params))

    def nextval(self, sequence):
        return int(self.query(f"select nextval('{sequence}') as n")[0]['n'])

    @contextmanager
    def transaction(self):
        self.con.execute('begin')
        try:
            yield
        except Exception:
            self.con.execute('rollback')
            raise
        else:
            self.con.execute('commit')''')
_load('service', r'''from __future__ import annotations
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal
from typing import Iterable
from . import rules
SCHEMA = 'P01_NORDWERK.APP'

def _d(value) -> date:
    return value if isinstance(value, date) and (not isinstance(value, datetime)) else value.date() if isinstance(value, datetime) else date.fromisoformat(str(value))

def _now() -> str:
    return datetime.now(timezone.utc).replace(tzinfo=None).replace(microsecond=0).isoformat(sep=' ')

def sim_date(db) -> date:
    return _d(db.query(f'select sim_date from {SCHEMA}.SIM_CLOCK')[0]['sim_date'])

def advance_day(db, user: str, days: int=1) -> date:
    if days < 1:
        raise ValueError('days must be at least 1')
    with db.transaction():
        new = sim_date(db) + timedelta(days=days)
        db.execute(f'update {SCHEMA}.SIM_CLOCK set sim_date = cast(? as date)', [new.isoformat()])
        _log(db, user, 'ADVANCE_DAY', 'CLOCK', new.isoformat(), f'+{days} day(s)')
    return new

def customers(db) -> list[dict]:
    return db.query(f'select * from {SCHEMA}.MD_CUSTOMER order by customer_id')

def materials(db) -> list[dict]:
    return db.query(f'select * from {SCHEMA}.MD_MATERIAL order by sku_id')

def stock_overview(db) -> list[dict]:
    return db.query(f'select m.sku_id, m.material_description, m.material_type, s.on_hand_qty,\n                   s.reserved_qty, s.available_qty\n            from {SCHEMA}.MD_MATERIAL m\n            left join {SCHEMA}.V_STOCK s on s.sku_id = m.sku_id\n            order by m.sku_id')

def _stock_position(db, sku_id: str) -> tuple[Decimal, Decimal]:
    rows = db.query(f'select on_hand_qty, available_qty from {SCHEMA}.V_STOCK where sku_id = ?', [sku_id])
    if not rows:
        return (Decimal(0), Decimal(0))
    return (Decimal(rows[0]['on_hand_qty']), Decimal(rows[0]['available_qty']))

def plan_order(db, customer_id: str, lines: Iterable[dict], promise_buffer_days: int=0, order_date: date | None=None) -> list[rules.LinePlan]:
    order_date = order_date or sim_date(db)
    cust = db.query(f'select * from {SCHEMA}.MD_CUSTOMER where customer_id = ?', [customer_id])
    if not cust:
        raise ValueError(f'unknown customer {customer_id}')
    cust = cust[0]
    plans, used = ([], {})
    for ln in lines:
        mat = db.query(f'select * from {SCHEMA}.MD_MATERIAL where sku_id = ?', [ln['sku_id']])
        if not mat:
            raise ValueError(f"material {ln['sku_id']} is not sellable or unknown")
        mat = mat[0]
        _, avail = _stock_position(db, ln['sku_id'])
        avail -= used.get(ln['sku_id'], Decimal(0))
        plan = rules.plan_line(sku_id=ln['sku_id'], qty=Decimal(str(ln['qty'])), requested_date=_d(ln['requested_date']), order_date=order_date, available_qty=avail, list_price=Decimal(str(mat['list_price_eur'])), discount_pct=Decimal(str(cust['discount_pct'] or 0)), planned_lead_time_days=int(mat['planned_lead_time_days'] or 0), safety_days=int(mat['safety_days']), carrier_days=int(cust['carrier_days_base'] or 0), promise_buffer_days=promise_buffer_days)
        used[ln['sku_id']] = used.get(ln['sku_id'], Decimal(0)) + plan.stock_qty
        plans.append(plan)
    return plans

def create_order(db, customer_id: str, order_type: str, lines: list[dict], user: str, reject_late: bool=False, promise_buffer_days: int=0) -> dict:
    if order_type not in rules.ORDER_TYPES:
        raise ValueError(f'order type must be one of {sorted(rules.ORDER_TYPES)}')
    if not lines:
        raise ValueError('an order needs at least one item')
    with db.transaction():
        today = sim_date(db)
        plans = plan_order(db, customer_id, lines, promise_buffer_days, today)
        so = db.nextval(f'{SCHEMA}.SEQ_SALES_ORDER')
        db.execute(f"insert into {SCHEMA}.ORDER_HEADER (sales_order, order_date, customer_id, order_type,\n                 rush_flag, n_items, status, created_by, created_at)\n                values (?, cast(? as date), ?, ?, ?, ?, 'OPEN', ?, cast(? as timestamp))", [so, today.isoformat(), customer_id, order_type, 1 if order_type == 'RO' else 0, len(plans), user, _now()])
        confirmed_any = False
        for idx, plan in enumerate(plans, start=1):
            item, lost, reason = (idx * 10, Decimal(0), None)
            if reject_late and plan.late_days > 0:
                plan, lost = rules.apply_rejection(plan)
                reason = rules.REJECT_REASON
            db.execute(f'insert into {SCHEMA}.ORDER_ITEM (sales_order, item, sku_id, qty, net_price_eur,\n                     requested_date, offered_promise_date, rejection_reason, lost_qty)\n                    values (?, ?, ?, ?, ?, cast(? as date), cast(? as date), ?, ?)', [so, item, plan.sku_id, plan.qty, plan.net_price_eur, plan.requested_date.isoformat(), plan.promise_date.isoformat() if plan.promise_date else None, reason, lost])
            for s in plan.schedule:
                confirmed_any = True
                db.execute(f'insert into {SCHEMA}.ORDER_SCHEDULE (sales_order, item, sched_line, confirmed_qty,\n                         confirmed_date, created_on, atp_basis, delivered_qty, cancel_qty, cancel_date)\n                        values (?, ?, ?, ?, cast(? as date), cast(? as date), ?, 0, 0, null)', [so, item, s.sched_line, s.qty, s.date.isoformat(), today.isoformat(), s.atp_basis])
        if not confirmed_any:
            db.execute(f"update {SCHEMA}.ORDER_HEADER set status = 'CANCELLED' where sales_order = ?", [so])
        _log(db, user, 'CREATE_ORDER', 'SALES_ORDER', str(so), f'customer {customer_id}, {len(plans)} item(s), reject_late={reject_late}')
    return {'sales_order': so, 'plans': plans}

def list_orders(db, limit: int=100) -> list[dict]:
    return db.query(f'select h.sales_order, h.order_date, h.customer_id, h.order_type, h.status, h.n_items,\n                   h.created_by, coalesce(sum(i.qty * i.net_price_eur), 0) as order_value_eur\n            from {SCHEMA}.ORDER_HEADER h\n            left join {SCHEMA}.ORDER_ITEM i on i.sales_order = h.sales_order\n            group by h.sales_order, h.order_date, h.customer_id, h.order_type, h.status, h.n_items, h.created_by\n            order by h.sales_order desc limit {int(limit)}')

def get_order(db, sales_order: int) -> dict:
    head = db.query(f'select * from {SCHEMA}.ORDER_HEADER where sales_order = ?', [sales_order])
    if not head:
        raise ValueError(f'sales order {sales_order} not found')
    return {'header': head[0], 'lines': db.query(f'select * from {SCHEMA}.V_ORDER_LINES where sales_order = ? order by item, sched_line', [sales_order]), 'deliveries': db.query(f'select d.delivery, d.status, d.goods_issue_date, i.item, i.sku_id, i.qty, i.promise_date,\n                       i.delivered_date, i.delay_days\n                from {SCHEMA}.DELIVERY_HEADER d join {SCHEMA}.DELIVERY_ITEM i on i.delivery = d.delivery\n                where d.sales_order = ? order by d.delivery, i.item', [sales_order])}

def cancel_item(db, sales_order: int, item: int, user: str) -> None:
    with db.transaction():
        rows = db.query(f'select sched_line, confirmed_qty, delivered_qty, cancel_qty from {SCHEMA}.ORDER_SCHEDULE\n                where sales_order = ? and item = ?', [sales_order, item])
        open_total = sum((Decimal(r['confirmed_qty']) - Decimal(r['delivered_qty']) - Decimal(r['cancel_qty']) for r in rows), Decimal(0))
        if open_total <= 0:
            raise ValueError('nothing open to cancel on this item')
        db.execute(f'update {SCHEMA}.ORDER_SCHEDULE\n                set cancel_qty = confirmed_qty - delivered_qty, cancel_date = cast(? as date)\n                where sales_order = ? and item = ?', [sim_date(db).isoformat(), sales_order, item])
        db.execute(f'update {SCHEMA}.ORDER_ITEM set lost_qty = lost_qty + ?, rejection_reason = ? where sales_order = ? and item = ?', [open_total, 'CANCELLED_BY_USER', sales_order, item])
        _refresh_status(db, sales_order)
        _log(db, user, 'CANCEL_ITEM', 'SALES_ORDER', f'{sales_order}/{item}', f'qty {open_total}')

def _refresh_status(db, sales_order: int) -> None:
    r = db.query(f'select count(*) as n, coalesce(sum(confirmed_qty - delivered_qty - cancel_qty), 0) as open_qty,\n                   coalesce(sum(delivered_qty), 0) as delivered_qty\n            from {SCHEMA}.ORDER_SCHEDULE where sales_order = ?', [sales_order])[0]
    if r['n'] and Decimal(r['open_qty']) > 0:
        status = 'OPEN'
    elif Decimal(r['delivered_qty']) > 0:
        status = 'COMPLETED'
    else:
        status = 'CANCELLED'
    db.execute(f'update {SCHEMA}.ORDER_HEADER set status = ? where sales_order = ?', [status, sales_order])

def create_delivery(db, sales_order: int, user: str) -> int:
    with db.transaction():
        today = sim_date(db)
        cust = db.query(f'select customer_id, status from {SCHEMA}.ORDER_HEADER where sales_order = ?', [sales_order])
        if not cust:
            raise ValueError(f'sales order {sales_order} not found')
        if cust[0]['status'] != 'OPEN':
            raise ValueError(f"sales order {sales_order} is {cust[0]['status']}, nothing to deliver")
        open_lines = db.query(f"select l.item, l.sched_line, l.sku_id, l.atp_basis, l.confirmed_date,\n                       l.open_qty - coalesce(p.picked_qty, 0) as open_qty\n                from {SCHEMA}.V_ORDER_LINES l\n                left join (select di.so_item as item, di.sched_line, sum(di.qty) as picked_qty\n                           from {SCHEMA}.DELIVERY_ITEM di join {SCHEMA}.DELIVERY_HEADER dh on dh.delivery = di.delivery\n                           where di.sales_order = ? and dh.status = 'CREATED' group by di.so_item, di.sched_line) p\n                  on p.item = l.item and p.sched_line = l.sched_line\n                where l.sales_order = ? and l.sched_line is not null\n                order by case l.atp_basis when 'STOCK' then 0 else 1 end, l.item, l.sched_line", [sales_order, sales_order])
        free, on_hand = ({}, {})
        picks = []
        for ln in open_lines:
            qty_open = Decimal(ln['open_qty'])
            if qty_open <= 0:
                continue
            sku = ln['sku_id']
            if sku not in on_hand:
                oh, av = _stock_position(db, sku)
                on_hand[sku], free[sku] = (oh, av)
            cap = on_hand[sku] if ln['atp_basis'] == rules.STOCK else free[sku]
            qty = min(qty_open, max(cap, Decimal(0)))
            if qty <= 0:
                continue
            on_hand[sku] -= qty
            if ln['atp_basis'] != rules.STOCK:
                free[sku] -= qty
            picks.append((ln, qty))
        if not picks:
            raise ValueError('nothing can be delivered yet (no stock for the open lines)')
        delivery = db.nextval(f'{SCHEMA}.SEQ_DELIVERY')
        db.execute(f"insert into {SCHEMA}.DELIVERY_HEADER (delivery, sales_order, customer_id, created_on, goods_issue_date,\n                 status, created_by, created_at) values (?, ?, ?, cast(? as date), null, 'CREATED', ?, cast(? as timestamp))", [delivery, sales_order, cust[0]['customer_id'], today.isoformat(), user, _now()])
        for n, (ln, qty) in enumerate(picks, start=1):
            db.execute(f'insert into {SCHEMA}.DELIVERY_ITEM (delivery, item, sales_order, so_item, sched_line, sku_id, qty,\n                     promise_date, delivered_date, delay_days) values (?, ?, ?, ?, ?, ?, ?, cast(? as date), null, null)', [delivery, n * 10, sales_order, ln['item'], ln['sched_line'], ln['sku_id'], qty, _d(ln['confirmed_date']).isoformat()])
        _log(db, user, 'CREATE_DELIVERY', 'DELIVERY', str(delivery), f'order {sales_order}, {len(picks)} item(s)')
    return delivery

def post_goods_issue(db, delivery: int, user: str) -> int:
    with db.transaction():
        today = sim_date(db)
        head = db.query(f'select * from {SCHEMA}.DELIVERY_HEADER where delivery = ?', [delivery])
        if not head:
            raise ValueError(f'delivery {delivery} not found')
        if head[0]['status'] != 'CREATED':
            raise ValueError(f"delivery {delivery} is already {head[0]['status']}")
        items = db.query(f'select * from {SCHEMA}.DELIVERY_ITEM where delivery = ? order by item', [delivery])
        per_sku = {}
        for it in items:
            per_sku[it['sku_id']] = per_sku.get(it['sku_id'], Decimal(0)) + Decimal(it['qty'])
        for sku, qty in per_sku.items():
            oh, _ = _stock_position(db, sku)
            if oh < qty:
                raise ValueError(f'not enough stock of {sku}: on hand {oh}, needed {qty}')
        mat_doc = db.nextval(f'{SCHEMA}.SEQ_MAT_DOC')
        for sku, qty in per_sku.items():
            db.execute(f'update {SCHEMA}.STOCK set on_hand_qty = on_hand_qty - ?, updated_at = cast(? as timestamp) where sku_id = ?', [qty, _now(), sku])
            db.execute(f"insert into {SCHEMA}.GOODS_MOVEMENT (mat_doc, sku_id, movement_type, qty_signed, posting_date,\n                     ref_doc_type, ref_doc, created_by, created_at)\n                    values (?, ?, 601, ?, cast(? as date), 'DELIVERY', ?, ?, cast(? as timestamp))", [mat_doc, sku, -qty, today.isoformat(), str(delivery), user, _now()])
        for it in items:
            late = rules.delay_days(_d(it['promise_date']), today)
            db.execute(f'update {SCHEMA}.DELIVERY_ITEM set delivered_date = cast(? as date), delay_days = ? where delivery = ? and item = ?', [today.isoformat(), late, delivery, it['item']])
            db.execute(f'update {SCHEMA}.ORDER_SCHEDULE set delivered_qty = delivered_qty + ? where sales_order = ? and item = ? and sched_line = ?', [it['qty'], it['sales_order'], it['so_item'], it['sched_line']])
        db.execute(f"update {SCHEMA}.DELIVERY_HEADER set status = 'ISSUED', goods_issue_date = cast(? as date) where delivery = ?", [today.isoformat(), delivery])
        _refresh_status(db, head[0]['sales_order'])
        _log(db, user, 'GOODS_ISSUE', 'DELIVERY', str(delivery), f'mat doc {mat_doc}')
    return mat_doc

def list_open_deliveries(db) -> list[dict]:
    return db.query(f"select d.delivery, d.sales_order, d.customer_id, d.created_on, d.status,\n                   count(*) as n_items, sum(i.qty) as qty\n            from {SCHEMA}.DELIVERY_HEADER d join {SCHEMA}.DELIVERY_ITEM i on i.delivery = d.delivery\n            where d.status = 'CREATED' group by d.delivery, d.sales_order, d.customer_id, d.created_on, d.status\n            order by d.delivery")

def goods_receipt(db, sku_id: str, qty: Decimal, user: str) -> int:
    qty = Decimal(str(qty))
    if qty <= 0:
        raise ValueError('quantity must be positive')
    if not db.query(f'select 1 as x from {SCHEMA}.MD_MATERIAL where sku_id = ?', [sku_id]):
        raise ValueError(f'unknown or non-sellable material {sku_id}')
    with db.transaction():
        today = sim_date(db)
        if db.query(f'select 1 as x from {SCHEMA}.STOCK where sku_id = ?', [sku_id]):
            db.execute(f'update {SCHEMA}.STOCK set on_hand_qty = on_hand_qty + ?, updated_at = cast(? as timestamp) where sku_id = ?', [qty, _now(), sku_id])
        else:
            db.execute(f'insert into {SCHEMA}.STOCK (sku_id, on_hand_qty, updated_at) values (?, ?, cast(? as timestamp))', [sku_id, qty, _now()])
        mat_doc = db.nextval(f'{SCHEMA}.SEQ_MAT_DOC')
        db.execute(f"insert into {SCHEMA}.GOODS_MOVEMENT (mat_doc, sku_id, movement_type, qty_signed, posting_date,\n                 ref_doc_type, ref_doc, created_by, created_at)\n                values (?, ?, 101, ?, cast(? as date), 'MANUAL', null, ?, cast(? as timestamp))", [mat_doc, sku_id, qty, today.isoformat(), user, _now()])
        _log(db, user, 'GOODS_RECEIPT', 'MAT_DOC', str(mat_doc), f'{sku_id} +{qty}')
    return mat_doc

def _log(db, user: str, action: str, doc_type: str, doc_id: str, detail: str) -> None:
    db.execute(f'insert into {SCHEMA}.EVENT_LOG (event_id, event_ts, sim_date, user_id, action, doc_type, doc_id, detail)\n            select ?, cast(? as timestamp), sim_date, ?, ?, ?, ?, ? from {SCHEMA}.SIM_CLOCK', [db.nextval(f'{SCHEMA}.SEQ_EVENT'), _now(), user, action, doc_type, doc_id, detail])

def event_log(db, limit: int=100) -> list[dict]:
    return db.query(f'select * from {SCHEMA}.EVENT_LOG order by event_id desc limit {int(limit)}')''')
import os
import sys
from datetime import timedelta
from decimal import Decimal
from pathlib import Path
import pandas as pd
import streamlit as st
pass
from simulator import rules, service as svc
from simulator.db import SnowflakeConnectorDb, SnowparkDb
st.set_page_config(page_title='Nordwerk order simulator', layout='wide')
st.markdown('\n<style>\n.shell {background:#354a5f;color:#fff;padding:.55rem 1rem;border-radius:4px;display:flex;gap:2rem;align-items:baseline}\n.shell b {font-size:1.05rem}\n.shell span {opacity:.85;font-size:.9rem}\n.doc {font-family:ui-monospace,Menlo,monospace;font-weight:600}\ndiv[data-testid="stMetricValue"] {font-size:1.3rem}\n</style>\n', unsafe_allow_html=True)
SCREENS = {'VA01': 'Create sales order', 'VA03': 'Display / change sales orders', 'VL01N': 'Deliveries and goods issue', 'MMBE': 'Stock overview', 'MIGO': 'Goods receipt', 'LOG': 'Event log and clock'}

@st.cache_resource
def get_db():
    try:
        from snowflake.snowpark.context import get_active_session
        session = get_active_session()
    except Exception:
        session = None
    if session is not None:
        return SnowparkDb(session)
    return SnowflakeConnectorDb.connect(account=os.environ['SNOWFLAKE_ACCOUNT'], user=os.environ['SNOWFLAKE_USER'], authenticator=os.environ.get('SNOWFLAKE_AUTHENTICATOR', 'externalbrowser'), role=os.environ.get('SNOWFLAKE_ROLE', 'CLAUDE_ROLE'), warehouse=os.environ.get('SNOWFLAKE_WAREHOUSE', 'P01_TRANSFORM_WH'), database='P01_NORDWERK', schema='APP')

def frame(rows) -> pd.DataFrame:
    df = pd.DataFrame(rows)
    for c in df.columns:
        if df[c].map(lambda v: isinstance(v, Decimal)).any():
            df[c] = df[c].astype(float)
    return df

def fail(e: Exception):
    st.error(str(e))

def done(message: str):
    st.session_state['flash'] = message
    st.rerun()
db = get_db()
user = db.query('select current_user() as u')[0]['u']
today = svc.sim_date(db)
st.markdown(f'<div class="shell"><b>Nordwerk order simulator</b><span>Simulation date {today:%d.%m.%Y}</span><span>User {user}</span></div>', unsafe_allow_html=True)

def _jump():
    c = st.session_state.tcode_in.strip().upper()
    if c in SCREENS:
        st.session_state.screen = c

def _menu_changed():
    st.session_state.tcode_in = st.session_state.screen
st.session_state.setdefault('screen', 'VA01')
st.session_state.setdefault('tcode_in', st.session_state.screen)
left, right = st.columns([1, 4])
with left:
    st.text_input('Transaction', key='tcode_in', on_change=_jump, help='VA01, VA03, VL01N, MMBE, MIGO, LOG')
    choice = st.radio('Menu', list(SCREENS), key='screen', on_change=_menu_changed, format_func=lambda k: f'{k}  {SCREENS[k]}', label_visibility='collapsed')
with right:
    st.subheader(f'{choice}  {SCREENS[choice]}')
    if 'flash' in st.session_state:
        st.success(st.session_state.pop('flash'))
    if choice == 'VA01':
        customers, mats = (svc.customers(db), svc.materials(db))
        c1, c2, c3 = st.columns([3, 2, 2])
        cust = c1.selectbox('Sold-to party', [c['customer_id'] for c in customers], format_func=lambda i: next((f"{c['customer_id']}  {c['customer_name']}" for c in customers if c['customer_id'] == i)))
        otype = c2.selectbox('Order type', list(rules.ORDER_TYPES), format_func=lambda k: f'{k}  {rules.ORDER_TYPES[k]}')
        reject = c3.checkbox('Customer rejects late dates', help='Parts that cannot ship by the requested date are lost.')
        grid = st.data_editor(pd.DataFrame({'sku_id': [mats[0]['sku_id']], 'qty': [1], 'requested_date': [today + timedelta(days=14)]}), num_rows='dynamic', key='va01_grid', column_config={'sku_id': st.column_config.SelectboxColumn('Material', options=[m['sku_id'] for m in mats], required=True), 'qty': st.column_config.NumberColumn('Quantity', min_value=1, step=1, required=True), 'requested_date': st.column_config.DateColumn('Requested date', min_value=today, required=True)})
        lines = [{'sku_id': r.sku_id, 'qty': int(r.qty), 'requested_date': r.requested_date} for r in grid.itertuples() if pd.notna(r.sku_id) and pd.notna(r.qty) and pd.notna(r.requested_date)]
        b1, b2, _ = st.columns([1, 1, 4])
        if b1.button('Check availability') and lines:
            try:
                plans = svc.plan_order(db, cust, lines)
                st.dataframe(frame([{'Material': p.sku_id, 'Qty': p.qty, 'Net price': p.net_price_eur, 'Requested': p.requested_date, 'From stock': p.stock_qty, 'Replenish': p.replenish_qty, 'Promise date': p.promise_date, 'Late (days)': p.late_days} for p in plans]), hide_index=True)
            except Exception as e:
                fail(e)
        if b2.button('Save order', type='primary') and lines:
            try:
                res = svc.create_order(db, cust, otype, lines, user, reject_late=reject)
                st.success(f"Standard order {res['sales_order']} has been saved.")
            except Exception as e:
                fail(e)
    elif choice == 'VA03':
        orders = svc.list_orders(db, 200)
        if not orders:
            st.info('No orders yet. Create one in VA01.')
        else:
            st.dataframe(frame(orders), hide_index=True)
            so = st.selectbox('Sales order', [o['sales_order'] for o in orders])
            o = svc.get_order(db, so)
            h = o['header']
            m1, m2, m3, m4 = st.columns(4)
            m1.metric('Status', h['status'])
            m2.metric('Customer', h['customer_id'])
            m3.metric('Order date', f"{h['order_date']:%d.%m.%Y}")
            m4.metric('Type', h['order_type'])
            st.caption('Schedule lines (what is confirmed, from stock or replenishment)')
            st.dataframe(frame(o['lines']), hide_index=True)
            if o['deliveries']:
                st.caption('Deliveries')
                st.dataframe(frame(o['deliveries']), hide_index=True)
            items = sorted({l['item'] for l in o['lines']})
            ci1, ci2 = st.columns([1, 5])
            item = ci1.selectbox('Item', items)
            if ci2.button('Cancel open quantity of this item'):
                try:
                    svc.cancel_item(db, so, item, user)
                    done(f'Item {item} cancelled.')
                except Exception as e:
                    fail(e)
    elif choice == 'VL01N':
        open_orders = [o for o in svc.list_orders(db, 200) if o['status'] == 'OPEN']
        a, b = st.columns(2)
        with a:
            st.caption('1. Create delivery (picks what is deliverable now)')
            if open_orders:
                so = st.selectbox('Open sales order', [o['sales_order'] for o in open_orders])
                if st.button('Create delivery'):
                    try:
                        done(f'Delivery {svc.create_delivery(db, so, user)} created.')
                    except Exception as e:
                        fail(e)
            else:
                st.info('No open orders.')
        with b:
            st.caption('2. Post goods issue (stock goes down, order line is delivered)')
            dels = svc.list_open_deliveries(db)
            if dels:
                st.dataframe(frame(dels), hide_index=True)
                d = st.selectbox('Delivery', [x['delivery'] for x in dels])
                if st.button('Post goods issue', type='primary'):
                    try:
                        done(f'Goods issue posted, material document {svc.post_goods_issue(db, d, user)}.')
                    except Exception as e:
                        fail(e)
            else:
                st.info('No deliveries waiting for goods issue.')
    elif choice == 'MMBE':
        df = frame(svc.stock_overview(db))
        q = st.text_input('Filter material')
        if q:
            df = df[df['sku_id'].str.contains(q, case=False) | df['material_description'].str.contains(q, case=False, na=False)]
        st.dataframe(df, hide_index=True)
        st.caption('Reserved = confirmed from stock and not yet delivered. Available = on hand - reserved.')
    elif choice == 'MIGO':
        mats = svc.materials(db)
        sku = st.selectbox('Material', [m['sku_id'] for m in mats])
        qty = st.number_input('Quantity received', min_value=1, value=10, step=1)
        if st.button('Post goods receipt', type='primary'):
            try:
                done(f'Material document {svc.goods_receipt(db, sku, Decimal(qty), user)} posted (movement 101).')
            except Exception as e:
                fail(e)
    else:
        n = st.number_input('Days to advance', min_value=1, value=1, step=1)
        if st.button('Advance simulation date'):
            done(f'Simulation date is now {svc.advance_day(db, user, int(n)):%d.%m.%Y}.')
        st.dataframe(frame(svc.event_log(db, 200)), hide_index=True)
