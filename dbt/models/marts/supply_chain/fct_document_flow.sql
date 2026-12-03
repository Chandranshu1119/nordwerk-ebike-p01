-- Document chain links for end-to-end traceability. Grain: scenario_id + predecessor + successor item.
select
    scenario_id,
    predecessor_type,
    predecessor_doc,
    predecessor_item,
    successor_type,
    successor_doc,
    successor_item,
    sku_id,
    flow_qty,
    flow_date
from {{ ref('int_document_flow') }}
