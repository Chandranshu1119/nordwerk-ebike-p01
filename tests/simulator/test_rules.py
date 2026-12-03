from datetime import date
from decimal import Decimal as D

import pytest

from simulator import rules

ORDER = date(2026, 11, 1)


def plan(qty, available, requested=date(2026, 11, 20), **kw):
    args = dict(sku_id="EB-1", qty=D(qty), requested_date=requested, order_date=ORDER,
                available_qty=D(available), list_price=D(2000), discount_pct=D("0.04"),
                planned_lead_time_days=10, safety_days=3, carrier_days=2)
    args.update(kw)
    return rules.plan_line(**args)


def test_net_price_applies_discount():
    assert rules.net_price(D(2000), D("0.04")) == D("1920.00")
    assert rules.net_price(D("1999.99"), D("0")) == D("1999.99")


def test_full_stock_is_one_stock_line_on_requested_date():
    p = plan(5, 10)
    assert [(s.atp_basis, s.qty, s.date) for s in p.schedule] == [("STOCK", D(5), date(2026, 11, 20))]
    assert p.late_days == 0 and p.promise_date == date(2026, 11, 20)


def test_stock_line_cannot_ship_before_carrier_transit():
    p = plan(5, 10, requested=ORDER)               # wants it today
    assert p.schedule[0].date == date(2026, 11, 4)  # +1 day pick, +2 carrier
    assert p.late_days == 3


def test_shortfall_splits_into_stock_and_replenish_lines():
    p = plan(8, 3, requested=date(2026, 11, 10))
    assert [(s.sched_line, s.atp_basis, s.qty) for s in p.schedule] == [(1, "STOCK", D(3)), (2, "REPLENISH", D(5))]
    assert p.schedule[0].date == date(2026, 11, 10)
    assert p.schedule[1].date == date(2026, 11, 16)  # 10 lead + 3 safety + 2 carrier
    assert p.promise_date == date(2026, 11, 16) and p.late_days == 6
    q = plan(8, 3, requested=date(2026, 11, 20))     # requested later than earliest: keep requested
    assert q.promise_date == date(2026, 11, 20) and q.late_days == 0


def test_no_stock_replenish_only_and_late():
    p = plan(4, 0, requested=date(2026, 11, 5))
    assert [s.atp_basis for s in p.schedule] == ["REPLENISH"]
    assert p.promise_date == date(2026, 11, 16) and p.late_days == 11


def test_promise_buffer_pushes_replenish_date():
    assert plan(4, 0, requested=ORDER, promise_buffer_days=3).schedule[0].date == date(2026, 11, 19)


def test_negative_available_counts_as_zero():
    assert rules.split_by_availability(D(5), D(-2)) == (D(0), D(5))


def test_reject_late_part_keeps_on_time_stock():
    p = plan(8, 3, requested=date(2026, 11, 10))
    kept, lost = rules.apply_rejection(p)
    assert lost == D(5) and kept.stock_qty == D(3) and kept.replenish_qty == D(0)
    assert kept.promise_date == date(2026, 11, 10)


def test_reject_everything_leaves_no_schedule():
    kept, lost = rules.apply_rejection(plan(4, 0, requested=date(2026, 11, 5)))
    assert lost == D(4) and kept.schedule == () and kept.promise_date is None


@pytest.mark.parametrize("qty,requested", [(0, date(2026, 11, 20)), (-1, date(2026, 11, 20)), (1, date(2026, 10, 1))])
def test_invalid_input_is_refused(qty, requested):
    with pytest.raises(ValueError):
        plan(qty, 5, requested=requested)


def test_delay_days():
    assert rules.delay_days(date(2026, 11, 10), date(2026, 11, 12)) == 2
    assert rules.delay_days(date(2026, 11, 10), date(2026, 11, 9)) == -1
