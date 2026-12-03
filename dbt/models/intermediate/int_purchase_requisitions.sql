-- Purchase requisitions from MRP and their conversion into purchase orders.
-- Grain: scenario_id, pr_id.

with requisitions as (

    {{ scenario_rows('stg_eban') }}

),

po_headers as (

    {{ scenario_rows('stg_ekko') }}

)

select
    requisitions.scenario_id,
    requisitions.pr_id,
    requisitions.sku_id,
    requisitions.qty                                                     as requested_qty,
    requisitions.created_on,
    requisitions.mrp_run_id,
    requisitions.forecast_run_id,
    requisitions.po_id,
    requisitions.po_id is not null                                       as is_converted,
    po_headers.po_date,
    datediff('day', requisitions.created_on, po_headers.po_date)         as days_to_po,
    requisitions.origin_change_id
from requisitions
left join po_headers
    on  po_headers.scenario_id = requisitions.scenario_id
    and po_headers.po_id = requisitions.po_id
