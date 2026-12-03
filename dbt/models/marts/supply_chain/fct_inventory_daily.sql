-- Daily stock position per material. Grain: scenario_id, snapshot_date, sku_id.
select
    scenario_id,
    snapshot_date,
    date_trunc('month', snapshot_date)::date   as month_start,
    sku_id,
    material_type,
    material_type = 'FERT'                     as is_finished_good,
    on_hand_qty,
    stock_value_eur,
    open_sales_qty,
    open_supply_qty,
    backlog_qty,
    is_stockout
from {{ ref('int_inventory_daily') }}
