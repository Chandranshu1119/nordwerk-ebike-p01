"""Drive the Streamlit screens headless (AppTest) against the DuckDB test database.

A fake Snowpark session stands in for get_active_session(), so the real
SnowparkDb adapter and every screen run end to end.
"""
import re
import sys
import types
from pathlib import Path

import pytest

streamlit_testing = pytest.importorskip("streamlit.testing.v1")
APP = str(Path(__file__).resolve().parents[2] / "app" / "streamlit_app.py")


class _Row(dict):
    def as_dict(self):
        return dict(self)


class _Result:
    def __init__(self, rows):
        self.rows = rows

    def collect(self):
        return self.rows


class FakeSession:
    def __init__(self, duck):
        self.duck = duck

    def sql(self, sql, params=None):
        if "current_user()" in sql:
            return _Result([_Row(u="TESTER")])
        sql = re.sub(r"select ([\w.]+)\.nextval as n", r"select nextval('\1') as n", sql)  # Snowflake -> DuckDB
        if sql.strip().lower() in ("begin", "commit", "rollback"):
            self.duck.con.execute(sql)
            return _Result([])
        cur = self.duck.con.execute(sql, params or [])
        if cur.description is None:
            return _Result([])
        cols = [c[0].upper() for c in cur.description]
        return _Result([_Row(zip(cols, r)) for r in cur.fetchall()])


@pytest.fixture()
def app(db, monkeypatch):
    mod = types.ModuleType("snowflake.snowpark.context")
    mod.get_active_session = lambda: FakeSession(db)
    for name in ("snowflake", "snowflake.snowpark"):
        monkeypatch.setitem(sys.modules, name, types.ModuleType(name))
    monkeypatch.setitem(sys.modules, "snowflake.snowpark.context", mod)
    import streamlit as st
    st.cache_resource.clear()
    at = streamlit_testing.AppTest.from_file(APP, default_timeout=30)
    at.run()
    return at, db


def test_every_screen_renders(app):
    at, _ = app
    assert not at.exception
    for code in ("VA01", "VA03", "VL01N", "MMBE", "MIGO", "LOG"):
        at.text_input(key="tcode_in").set_value(code).run()
        assert at.radio[0].value == code                    # typing a code opens that screen
        assert not at.exception, (code, at.exception)


def test_save_order_from_va01_posts_to_the_database(app):
    at, db = app
    at.button[1].click().run()                      # "Save order" (default grid row: 1 x first material)
    assert not at.exception
    assert any("has been saved" in s.value for s in at.success)
    assert db.query("select count(*) as n from APP.ORDER_HEADER")[0]["n"] == 1


def test_stock_screen_lists_materials(app):
    at, _ = app
    at.radio[0].set_value("MMBE").run()
    assert not at.exception
    assert len(at.dataframe[0].value) == 3


def test_menu_choice_updates_the_transaction_box(app):
    at, _ = app
    at.radio[0].set_value("MMBE").run()
    assert at.text_input(key="tcode_in").value == "MMBE"


def test_success_message_survives_the_rerun(app):
    at, db = app
    at.radio[0].set_value("MIGO").run()
    at.button[0].click().run()                               # Post goods receipt (default material, qty 10)
    assert not at.exception
    assert any("posted (movement 101)" in s.value for s in at.success)
    assert db.query("select count(*) as n from APP.GOODS_MOVEMENT")[0]["n"] == 1
