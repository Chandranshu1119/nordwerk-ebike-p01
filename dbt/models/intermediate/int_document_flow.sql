-- Links between documents (order -> delivery -> invoice -> payment, PO -> receipt -> invoice, ...).
-- Grain: scenario_id, predecessor and successor document item.

select
    scenario_id,
    pred_type          as predecessor_type,
    pred_doc           as predecessor_doc,
    pred_item          as predecessor_item,
    succ_type          as successor_type,
    succ_doc           as successor_doc,
    succ_item          as successor_item,
    sku_id,
    qty                as flow_qty,
    flow_date
from ({{ scenario_rows('stg_document_flow') }})
