-- Stock movements (material document items). Grain: scenario_id, mat_doc, item.
select
    scenario_id,
    mat_doc,
    item,
    posting_date,
    date_trunc('month', posting_date)::date    as posting_month,
    movement_type,
    movement_name,
    movement_category,
    sku_id,
    quantity,
    value_eur,
    is_inbound,
    ref_doc_type,
    ref_doc,
    ref_item,
    is_zero_quantity
from {{ ref('int_goods_movements') }}
