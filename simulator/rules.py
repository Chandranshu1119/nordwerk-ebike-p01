"""Pure business rules of the simulator (no database, no I/O).

The rules follow what the simulated history shows: a line served from stock is
promised close to the requested date; a line that needs replenishment is
promised after planned lead time plus safety days (plus any promise buffer).
A customer who cannot accept the promised date rejects (DATE_NOT_ACCEPTABLE).
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal

STOCK = "STOCK"
REPLENISH = "REPLENISH"
REJECT_REASON = "DATE_NOT_ACCEPTABLE"
ORDER_TYPES = {"OR": "Standard order", "RO": "Rush order", "ZSP": "Spare-parts web order"}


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
    schedule: tuple          # tuple[Scheduled, ...]
    promise_date: date | None
    late_days: int           # promise_date - requested_date, 0 when on time

    @property
    def stock_qty(self) -> Decimal:
        return sum((s.qty for s in self.schedule if s.atp_basis == STOCK), Decimal(0))

    @property
    def replenish_qty(self) -> Decimal:
        return sum((s.qty for s in self.schedule if s.atp_basis == REPLENISH), Decimal(0))


def net_price(list_price: Decimal, discount_pct: Decimal) -> Decimal:
    """List price less the dealer discount (discount_pct is a fraction, 0.04 = 4%)."""
    return (Decimal(list_price) * (Decimal(1) - Decimal(discount_pct))).quantize(Decimal("0.01"))


def earliest_from_stock(order_date: date, carrier_days: int) -> date:
    """Ship next day, then carrier transit."""
    return order_date + timedelta(days=1 + int(carrier_days))


def earliest_from_replenishment(order_date: date, planned_lead_time_days: int,
                                safety_days: int, promise_buffer_days: int,
                                carrier_days: int) -> date:
    return order_date + timedelta(days=int(planned_lead_time_days) + int(safety_days)
                                  + int(promise_buffer_days) + int(carrier_days))


def split_by_availability(qty: Decimal, available: Decimal) -> tuple[Decimal, Decimal]:
    """(from stock, from replenishment). Available stock is never negative."""
    qty, available = Decimal(qty), max(Decimal(available), Decimal(0))
    from_stock = min(qty, available)
    return from_stock, qty - from_stock


def plan_line(*, sku_id: str, qty: Decimal, requested_date: date, order_date: date,
              available_qty: Decimal, list_price: Decimal, discount_pct: Decimal,
              planned_lead_time_days: int, safety_days: int, carrier_days: int,
              promise_buffer_days: int = 0) -> LinePlan:
    """Availability check (ATP) for one order line: up to two schedule lines."""
    qty = Decimal(qty)
    if qty <= 0:
        raise ValueError("quantity must be positive")
    if requested_date < order_date:
        raise ValueError("requested date is before the order date")
    from_stock, to_replenish = split_by_availability(qty, available_qty)
    schedule, n = [], 0
    if from_stock > 0:
        n += 1
        d = max(requested_date, earliest_from_stock(order_date, carrier_days))
        schedule.append(Scheduled(n, from_stock, d, STOCK))
    if to_replenish > 0:
        n += 1
        d = max(requested_date, earliest_from_replenishment(
            order_date, planned_lead_time_days, safety_days, promise_buffer_days, carrier_days))
        schedule.append(Scheduled(n, to_replenish, d, REPLENISH))
    promise = max(s.date for s in schedule)
    return LinePlan(sku_id, qty, net_price(list_price, discount_pct), requested_date,
                    tuple(schedule), promise, max((promise - requested_date).days, 0))


def apply_rejection(plan: LinePlan) -> tuple[LinePlan, Decimal]:
    """Customer rejects the late part: keep only what ships on or before the request.

    Returns the reduced plan and the lost quantity. If nothing is on time the plan
    has no schedule lines and promise_date is None.
    """
    keep = tuple(s for s in plan.schedule if s.date <= plan.requested_date)
    lost = sum((s.qty for s in plan.schedule if s.date > plan.requested_date), Decimal(0))
    promise = max((s.date for s in keep), default=None)
    return (LinePlan(plan.sku_id, plan.qty, plan.net_price_eur, plan.requested_date, keep,
                     promise, 0), lost)


def delay_days(promise_date: date, delivered_date: date) -> int:
    return (delivered_date - promise_date).days
