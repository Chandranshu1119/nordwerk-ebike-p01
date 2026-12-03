-- Purchase requisitions and their conversion to purchase orders. Grain: scenario_id, pr_id.
select
    scenario_id,
    pr_id,
    sku_id,
    requested_qty,
    created_on,
    date_trunc('month', created_on)::date      as created_month,
    mrp_run_id,
    forecast_run_id,
    po_id,
    is_converted,
    po_date,
    days_to_po
from {{ ref('int_purchase_requisitions') }}
