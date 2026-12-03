"""Thin database adapters so the service layer runs on Snowflake and in tests (DuckDB).

All SQL uses `?` placeholders. Dates and timestamps are bound as ISO strings and
cast in SQL (`cast(? as date)`), which both engines accept.
"""
from __future__ import annotations

from contextlib import contextmanager
from typing import Any, Iterable, Protocol


class Db(Protocol):
    def query(self, sql: str, params: Iterable[Any] = ()) -> list[dict]: ...
    def execute(self, sql: str, params: Iterable[Any] = ()) -> None: ...
    def nextval(self, sequence: str) -> int: ...
    def transaction(self): ...


def _lower(row: dict) -> dict:
    return {k.lower(): v for k, v in row.items()}


class SnowflakeConnectorDb:
    """snowflake-connector-python connection (qmark binding)."""

    def __init__(self, conn):
        self.conn = conn

    @classmethod
    def connect(cls, **kwargs):
        import snowflake.connector
        snowflake.connector.paramstyle = "qmark"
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
        return int(self.query(f"select {sequence}.nextval as n")[0]["n"])

    @contextmanager
    def transaction(self):
        self.execute("begin")
        try:
            yield
        except Exception:
            self.execute("rollback")
            raise
        else:
            self.execute("commit")


class SnowparkDb:
    """Snowpark session (Streamlit in Snowflake)."""

    def __init__(self, session):
        self.session = session

    def query(self, sql, params=()):
        rows = self.session.sql(sql, params=list(params)).collect()
        return [_lower(r.as_dict()) for r in rows]

    def execute(self, sql, params=()):
        self.session.sql(sql, params=list(params)).collect()

    def nextval(self, sequence):
        return int(self.query(f"select {sequence}.nextval as n")[0]["n"])

    @contextmanager
    def transaction(self):
        self.execute("begin")
        try:
            yield
        except Exception:
            self.execute("rollback")
            raise
        else:
            self.execute("commit")


class DuckDb:
    """DuckDB connection for unit tests."""

    def __init__(self, con):
        self.con = con

    def query(self, sql, params=()):
        cur = self.con.execute(sql, list(params))
        cols = [c[0].lower() for c in cur.description]
        return [dict(zip(cols, r)) for r in cur.fetchall()]

    def execute(self, sql, params=()):
        self.con.execute(sql, list(params))

    def nextval(self, sequence):
        return int(self.query(f"select nextval('{sequence}') as n")[0]["n"])

    @contextmanager
    def transaction(self):
        self.con.execute("begin")
        try:
            yield
        except Exception:
            self.con.execute("rollback")
            raise
        else:
            self.con.execute("commit")
