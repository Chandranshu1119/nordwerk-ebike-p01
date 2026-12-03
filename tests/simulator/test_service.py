from datetime import date
from decimal import Decimal as D

import pytest

from simulator import service as svc

REQ = date(2026, 11, 20)


def line(sku="EB-1", qty=4, req=REQ):
    return {"sku_id": sku, "qty": qty, "requested_date": req}


def stock(db, sku):
    return db.query("select on_hand_qty, reserved_qty, available_qty from APP.V_STOCK where sku_id = ?", [sku])[0]


def test_create_order_from_stock_reserves_it(db):
    r = svc.create_order(db, "C1", "OR", [line(qty=4)], "SD_TEST")
    assert r["sales_order"] == 1000100000
    s = stock(db, "EB-1")
    assert (s["on_hand_qty"], s["reserved_qty"], s["available_qty"]) == (D(10), D(4), D(6))
    h = svc.get_order(db, r["sales_order"])
    assert h["header"]["status"] == "OPEN"
    assert [(l["atp_basis"], l["confirmed_qty"]) for l in h["lines"]] == [("STOCK", D(4))]
    assert h["lines"][0]["net_price_eur"] == D("1920.00")          # 2000 less 4% dealer discount


def test_second_order_sees_reduced_availability(db):
    svc.create_order(db, "C1", "OR", [line(qty=8)], "SD_TEST")
    r = svc.create_order(db, "C2", "OR", [line(qty=5)], "SD_TEST")  # 2 left in stock, 3 replenish
    lines = svc.get_order(db, r["sales_order"])["lines"]
    assert [(l["atp_basis"], l["confirmed_qty"]) for l in lines] == [("STOCK", D(2)), ("REPLENISH", D(3))]


def test_two_items_of_same_sku_share_stock(db):
    r = svc.create_order(db, "C1", "OR", [line(qty=7), line(qty=7)], "SD_TEST")
    lines = svc.get_order(db, r["sales_order"])["lines"]
    stock_qty = sum(l["confirmed_qty"] for l in lines if l["atp_basis"] == "STOCK")
    assert stock_qty == D(10)                                       # never more than on hand


def test_reject_late_books_lost_quantity(db):
    r = svc.create_order(db, "C1", "OR", [line("EB-2", 3, date(2026, 11, 5))], "SD_TEST", reject_late=True)
    o = svc.get_order(db, r["sales_order"])
    assert o["header"]["status"] == "CANCELLED"                     # nothing confirmed
    item = db_item(db, r["sales_order"])
    assert item["rejection_reason"] == "DATE_NOT_ACCEPTABLE" and item["lost_qty"] == D(3)


def db_item(db, so):
    return db.query("select * from APP.ORDER_ITEM where sales_order = ?", [so])[0]


def test_unknown_customer_or_material_is_refused(db):
    with pytest.raises(ValueError):
        svc.create_order(db, "NOPE", "OR", [line()], "SD_TEST")
    with pytest.raises(ValueError):
        svc.create_order(db, "C1", "OR", [line("XX-9")], "SD_TEST")
    with pytest.raises(ValueError):
        svc.create_order(db, "C1", "ZZ", [line()], "SD_TEST")
    assert db.query("select count(*) as n from APP.ORDER_HEADER")[0]["n"] == 0   # nothing half-posted


def test_failed_order_rolls_back_completely(db):
    with pytest.raises(ValueError):
        svc.create_order(db, "C1", "OR", [line(), line("XX-9")], "SD_TEST")       # 2nd item invalid
    for t in ("ORDER_HEADER", "ORDER_ITEM", "ORDER_SCHEDULE"):
        assert db.query(f"select count(*) as n from APP.{t}")[0]["n"] == 0


def test_delivery_and_goods_issue_move_stock_and_close_order(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=4)], "SD_TEST")["sales_order"]
    d = svc.create_delivery(db, so, "WH_TEST")
    assert stock(db, "EB-1")["on_hand_qty"] == D(10)                # nothing moves before goods issue
    svc.post_goods_issue(db, d, "WH_TEST")
    s = stock(db, "EB-1")
    assert (s["on_hand_qty"], s["reserved_qty"], s["available_qty"]) == (D(6), D(0), D(6))
    o = svc.get_order(db, so)
    assert o["header"]["status"] == "COMPLETED"
    assert o["deliveries"][0]["status"] == "ISSUED" and o["deliveries"][0]["delivered_date"] == date(2026, 11, 1)
    mv = db.query("select movement_type, qty_signed from APP.GOODS_MOVEMENT")
    assert mv == [{"movement_type": 601, "qty_signed": D(-4)}]


def test_goods_issue_twice_is_refused(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=2)], "SD_TEST")["sales_order"]
    d = svc.create_delivery(db, so, "WH_TEST")
    svc.post_goods_issue(db, d, "WH_TEST")
    with pytest.raises(ValueError):
        svc.post_goods_issue(db, d, "WH_TEST")


def test_replenish_line_waits_for_goods_receipt(db):
    so = svc.create_order(db, "C1", "OR", [line("EB-2", 3)], "SD_TEST")["sales_order"]   # no stock
    with pytest.raises(ValueError):
        svc.create_delivery(db, so, "WH_TEST")                      # nothing deliverable yet
    svc.goods_receipt(db, "EB-2", 5, "MM_TEST")
    d = svc.create_delivery(db, so, "WH_TEST")
    svc.post_goods_issue(db, d, "WH_TEST")
    assert stock(db, "EB-2")["on_hand_qty"] == D(2)
    assert svc.get_order(db, so)["header"]["status"] == "COMPLETED"


def test_late_goods_issue_records_delay(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=1, req=date(2026, 11, 5))], "SD_TEST")["sales_order"]
    svc.advance_day(db, "TEST", 9)                                  # sim date 2026-11-10, promised 11-05
    d = svc.create_delivery(db, so, "WH_TEST")
    svc.post_goods_issue(db, d, "WH_TEST")
    assert svc.get_order(db, so)["deliveries"][0]["delay_days"] == 5


def test_no_double_pick_before_goods_issue(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=4)], "SD_TEST")["sales_order"]
    svc.create_delivery(db, so, "WH_TEST")
    with pytest.raises(ValueError):
        svc.create_delivery(db, so, "WH_TEST")                      # already fully picked


def test_cancel_item_releases_reservation(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=6)], "SD_TEST")["sales_order"]
    svc.cancel_item(db, so, 10, "SD_TEST")
    assert stock(db, "EB-1")["reserved_qty"] == D(0)
    assert svc.get_order(db, so)["header"]["status"] == "CANCELLED"
    with pytest.raises(ValueError):
        svc.cancel_item(db, so, 10, "SD_TEST")


def test_partial_delivery_keeps_order_open(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=14)], "SD_TEST")["sales_order"]   # 10 stock + 4 replenish
    d = svc.create_delivery(db, so, "WH_TEST")
    svc.post_goods_issue(db, d, "WH_TEST")
    assert svc.get_order(db, so)["header"]["status"] == "OPEN"
    svc.goods_receipt(db, "EB-1", 4, "MM_TEST")
    svc.post_goods_issue(db, svc.create_delivery(db, so, "WH_TEST"), "WH_TEST")
    assert svc.get_order(db, so)["header"]["status"] == "COMPLETED"
    assert stock(db, "EB-1")["on_hand_qty"] == D(0)


def test_every_posting_is_in_the_event_log(db):
    so = svc.create_order(db, "C1", "OR", [line(qty=1)], "SD_TEST")["sales_order"]
    svc.post_goods_issue(db, svc.create_delivery(db, so, "WH_TEST"), "WH_TEST")
    actions = [e["action"] for e in reversed(svc.event_log(db))]
    assert actions == ["CREATE_ORDER", "CREATE_DELIVERY", "GOODS_ISSUE"]


def test_order_list_has_value(db):
    svc.create_order(db, "C1", "OR", [line(qty=2), line("SP-1", 10)], "SD_TEST")
    row = svc.list_orders(db)[0]
    assert row["order_value_eur"] == D(2) * D("1920.00") + D(10) * D("38.40")
