-- =============================================================================
-- P01 Nordwerk: SAP-style order simulator, Snowflake objects (schema APP).
--
-- The simulator is the live, transactional side of the project. The history in
-- RAW / PROD_* is read-only; the simulator writes only to APP, with SAP-like
-- tables (sales order VBAK/VBAP/VBEP, delivery LIKP/LIPS, stock MARD, goods
-- movements MSEG) and reads its master data and opening stock from the
-- governed layers:
--
--   PROD_MARTS.dim_customer, dim_material   -> APP.MD_CUSTOMER, APP.MD_MATERIAL
--   PROD_STAGING.stg_mard_snapshot (BASE)   -> APP.STOCK (opening stock, once)
--
-- Run as CLAUDE_ROLE (inherits P01_DEVELOPER, may create schemas) after
-- 01_environments.sql. Re-runnable: nothing is dropped or reset.
-- The block between BEGIN/END PORTABLE is plain ANSI SQL; the unit tests run it
-- unchanged on DuckDB, so keep Snowflake-only syntax outside it.
-- =============================================================================

create schema if not exists P01_NORDWERK.APP comment = 'SAP-style order simulator: live transactions';
use schema P01_NORDWERK.APP;

-- BEGIN PORTABLE DDL ----------------------------------------------------------

create sequence if not exists APP.SEQ_SALES_ORDER start with 1000100000;   -- history ends at 1000006766
create sequence if not exists APP.SEQ_DELIVERY    start with 8000100000;   -- history ends at 8000011824
create sequence if not exists APP.SEQ_MAT_DOC     start with 4900000000;
create sequence if not exists APP.SEQ_EVENT       start with 1;

-- Simulation clock: one row. "Today" for every transaction.
create table if not exists APP.SIM_CLOCK (
    sim_date date not null
);

-- Stock per SKU (SAP MARD). Opening position from the last BASE snapshot.
create table if not exists APP.STOCK (
    sku_id        varchar not null,
    on_hand_qty   decimal(18,3) not null,
    updated_at    timestamp not null,
    primary key (sku_id)
);

-- Sales order header (VBAK)
create table if not exists APP.ORDER_HEADER (
    sales_order   bigint not null,
    order_date    date not null,
    customer_id   varchar not null,
    order_type    varchar not null,          -- OR standard, RO rush, ZSP spare parts
    rush_flag     integer not null,
    n_items       integer not null,
    status        varchar not null,          -- OPEN, COMPLETED, CANCELLED
    created_by    varchar not null,
    created_at    timestamp not null,
    primary key (sales_order)
);

-- Sales order item (VBAP)
create table if not exists APP.ORDER_ITEM (
    sales_order         bigint not null,
    item                integer not null,
    sku_id              varchar not null,
    qty                 decimal(18,3) not null,
    net_price_eur       decimal(18,2) not null,
    requested_date      date not null,
    offered_promise_date date,
    rejection_reason    varchar,
    lost_qty            decimal(18,3) not null,
    primary key (sales_order, item)
);

-- Schedule line (VBEP): what is confirmed for which date, from stock or replenishment.
create table if not exists APP.ORDER_SCHEDULE (
    sales_order    bigint not null,
    item           integer not null,
    sched_line     integer not null,
    confirmed_qty  decimal(18,3) not null,
    confirmed_date date not null,
    created_on     date not null,
    atp_basis      varchar not null,         -- STOCK or REPLENISH
    delivered_qty  decimal(18,3) not null,
    cancel_qty     decimal(18,3) not null,
    cancel_date    date,
    primary key (sales_order, item, sched_line)
);

-- Outbound delivery header (LIKP) and item (LIPS)
create table if not exists APP.DELIVERY_HEADER (
    delivery          bigint not null,
    sales_order       bigint not null,
    customer_id       varchar not null,
    created_on        date not null,
    goods_issue_date  date,                  -- set when goods issue is posted
    status            varchar not null,      -- CREATED, ISSUED
    created_by        varchar not null,
    created_at        timestamp not null,
    primary key (delivery)
);

create table if not exists APP.DELIVERY_ITEM (
    delivery      bigint not null,
    item          integer not null,
    sales_order   bigint not null,
    so_item       integer not null,
    sched_line    integer not null,
    sku_id        varchar not null,
    qty           decimal(18,3) not null,
    promise_date  date not null,
    delivered_date date,
    delay_days    integer,
    primary key (delivery, item)
);

-- Goods movements (MKPF/MSEG): 601 goods issue to customer, 101 goods receipt.
create table if not exists APP.GOODS_MOVEMENT (
    mat_doc        bigint not null,
    sku_id         varchar not null,
    movement_type  integer not null,
    qty_signed     decimal(18,3) not null,
    posting_date   date not null,
    ref_doc_type   varchar not null,
    ref_doc        varchar,
    created_by     varchar not null,
    created_at     timestamp not null,
    primary key (mat_doc, sku_id)
);

-- Audit trail: every posting, who and when.
create table if not exists APP.EVENT_LOG (
    event_id    bigint not null,
    event_ts    timestamp not null,
    sim_date    date not null,
    user_id     varchar not null,
    action      varchar not null,
    doc_type    varchar,
    doc_id      varchar,
    detail      varchar,
    primary key (event_id)
);

-- Stock overview (MMBE): reserved = confirmed from stock, not yet delivered or cancelled.
create or replace view APP.V_STOCK as
select
    s.sku_id,
    s.on_hand_qty,
    coalesce(r.reserved_qty, 0)                        as reserved_qty,
    s.on_hand_qty - coalesce(r.reserved_qty, 0)        as available_qty,
    s.updated_at
from APP.STOCK s
left join (
    select i.sku_id,
           sum(l.confirmed_qty - l.delivered_qty - l.cancel_qty) as reserved_qty
    from APP.ORDER_SCHEDULE l
    join APP.ORDER_ITEM i on i.sales_order = l.sales_order and i.item = l.item
    where l.atp_basis = 'STOCK'
    group by i.sku_id
) r on r.sku_id = s.sku_id;

-- One row per schedule line with order, customer and delivery status (VA03 list).
create or replace view APP.V_ORDER_LINES as
select
    h.sales_order,
    i.item,
    l.sched_line,
    h.order_date,
    h.customer_id,
    h.order_type,
    i.sku_id,
    i.qty                                              as ordered_qty,
    i.net_price_eur,
    i.requested_date,
    l.atp_basis,
    l.confirmed_qty,
    l.confirmed_date,
    l.delivered_qty,
    l.cancel_qty,
    l.confirmed_qty - l.delivered_qty - l.cancel_qty   as open_qty,
    i.rejection_reason,
    i.lost_qty,
    h.status,
    h.created_by
from APP.ORDER_HEADER h
join APP.ORDER_ITEM i on i.sales_order = h.sales_order
left join APP.ORDER_SCHEDULE l on l.sales_order = i.sales_order and l.item = i.item;

-- END PORTABLE DDL ------------------------------------------------------------


-- Master data from the governed marts (read-only views) ------------------------
create or replace view APP.MD_CUSTOMER as
select customer_id, customer_name, city, country, size_class, payment_terms_days,
       discount_pct, carrier_days_base
from P01_NORDWERK.PROD_MARTS.dim_customer
where coalesce(is_possible_duplicate, false) = false;

create or replace view APP.MD_MATERIAL as
select sku_id, material_description, material_type, uom,
       coalesce(current_list_price_eur, master_list_price_eur)      as list_price_eur,
       planned_lead_time_days_master                                as planned_lead_time_days,
       case material_type when 'ROH' then 8 else 3 end              as safety_days
from P01_NORDWERK.PROD_MARTS.dim_material
where is_sellable = 1;

-- Opening position (once): last BASE stock snapshot, and the clock one day later.
insert into APP.STOCK (sku_id, on_hand_qty, updated_at)
select sku_id, on_hand_qty, current_timestamp()::timestamp_ntz
from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot
where _src_run_id = 'BASE'
  and not _is_exact_duplicate
  and snapshot_date = (select max(snapshot_date) from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot
                       where _src_run_id = 'BASE')
  and not exists (select 1 from APP.STOCK);

insert into APP.SIM_CLOCK (sim_date)
select dateadd(day, 1, max(snapshot_date))
from P01_NORDWERK.PROD_STAGING.stg_mard_snapshot
where _src_run_id = 'BASE'
  and not exists (select 1 from APP.SIM_CLOCK);

-- Smoke check: expect ~127 SKUs in stock, 1 clock row.
select (select count(*) from APP.STOCK) as stock_rows,
       (select count(*) from APP.SIM_CLOCK) as clock_rows,
       (select sim_date from APP.SIM_CLOCK) as sim_date,
       (select count(*) from APP.MD_CUSTOMER) as customers,
       (select count(*) from APP.MD_MATERIAL) as sellable_materials;
