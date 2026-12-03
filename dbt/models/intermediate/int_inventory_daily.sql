-- Daily stock position per material with stock-out flag.
-- Grain: scenario_id, snapshot_date, sku_id.

with snapshots as (

    {{ scenario_rows('stg_mard_snapshot') }}

),

materials as (

    {{ master_rows('stg_mara') }}

)

select
    snapshots.scenario_id,
    snapshots.snapshot_date,
    snapshots.sku_id,
    materials.material_type,
    materials.procurement_type,
    materials.is_sellable = 1                                     as is_sellable,
    snapshots.on_hand_qty,
    snapshots.value_eur                                           as stock_value_eur,
    snapshots.open_sales_qty,
    snapshots.open_supply_qty,
    -- Out of stock while customers are waiting for the material.
    snapshots.on_hand_qty <= 0 and snapshots.open_sales_qty > 0   as is_stockout,
    greatest(snapshots.open_sales_qty - greatest(snapshots.on_hand_qty, 0), 0) as backlog_qty
from snapshots
left join materials
    on materials.sku_id = snapshots.sku_id
