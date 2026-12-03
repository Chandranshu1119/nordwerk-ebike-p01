"""Test database: the portable DDL from ops/snowflake/03_app.sql on DuckDB."""
import re
from pathlib import Path

import duckdb
import pytest

from simulator.db import DuckDb
from simulator import service

DDL = Path(__file__).resolve().parents[2] / "ops" / "snowflake" / "03_app.sql"


def portable_ddl() -> list[str]:
    text = DDL.read_text()
    block = re.search(r"-- BEGIN PORTABLE DDL -+\n(.*?)-- END PORTABLE DDL", text, re.S).group(1)
    return [s.strip() for s in block.split(";") if s.strip()]


@pytest.fixture()
def db():
    con = duckdb.connect()
    con.execute("attach ':memory:' as P01_NORDWERK")        # same three-part names as Snowflake
    con.execute("create schema P01_NORDWERK.APP")
    con.execute("use P01_NORDWERK")
    for stmt in portable_ddl():
        con.execute(stmt)
    # Master data (in Snowflake these are views on PROD_MARTS)
    con.execute("""create table APP.MD_CUSTOMER as select * from (values
        ('C1', 'Fietsen B.V.', 'Arnhem', 'NL', 'MEDIUM', 60, 0.04, 2),
        ('C2', 'Pedelec GmbH', 'Stuttgart', 'DE', 'SMALL', 30, 0.00, 3))
        t(customer_id, customer_name, city, country, size_class, payment_terms_days, discount_pct, carrier_days_base)""")
    con.execute("""create table APP.MD_MATERIAL as select * from (values
        ('EB-1', 'E-bike one', 'FERT', 'EA', 2000.00, 10, 3),
        ('EB-2', 'E-bike two', 'FERT', 'EA', 2500.00, 20, 3),
        ('SP-1', 'Spare part', 'HALB', 'EA', 40.00, 5, 3))
        t(sku_id, material_description, material_type, uom, list_price_eur, planned_lead_time_days, safety_days)""")
    con.execute("insert into APP.STOCK values ('EB-1', 10, '2026-11-01 00:00:00'), ('EB-2', 0, '2026-11-01 00:00:00'), "
                "('SP-1', 100, '2026-11-01 00:00:00')")
    con.execute("insert into APP.SIM_CLOCK values ('2026-11-01')")
    return DuckDb(con)
