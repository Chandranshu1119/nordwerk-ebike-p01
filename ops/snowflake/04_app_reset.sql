-- =============================================================================
-- P01 order simulator: reset to the opening position (demo / after tests).
-- Deletes every simulator transaction in APP, restores opening stock from the
-- last BASE snapshot, sets the clock back and restarts the document numbers.
-- History in RAW and PROD_* is not touched. Run as CLAUDE_ROLE.
-- =============================================================================
use schema P01_NORDWERK.APP;

truncate table APP.EVENT_LOG;
truncate table APP.GOODS_MOVEMENT;
truncate table APP.DELIVERY_ITEM;
truncate table APP.DELIVERY_HEADER;
truncate table APP.ORDER_SCHEDULE;
truncate table APP.ORDER_ITEM;
truncate table APP.ORDER_HEADER;
truncate table APP.STOCK;
truncate table APP.SIM_CLOCK;

create or replace sequence APP.SEQ_SALES_ORDER start with 1000100000;
create or replace sequence APP.SEQ_DELIVERY    start with 8000100000;
create or replace sequence APP.SEQ_MAT_DOC     start with 4900000000;
create or replace sequence APP.SEQ_EVENT       start with 1;

insert into APP.STOCK (sku_id, on_hand_qty, updated_at)
select sku_id, on_hand_qty, current_timestamp()::timestamp_ntz
from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot
where _src_run_id = 'BASE' and not _is_exact_duplicate
  and snapshot_date = (select max(snapshot_date) from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot
                       where _src_run_id = 'BASE');

insert into APP.SIM_CLOCK (sim_date)
select dateadd(day, 1, max(snapshot_date))
from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot where _src_run_id = 'BASE';

select (select count(*) from APP.STOCK) as stock_rows, (select sim_date from APP.SIM_CLOCK) as sim_date;
