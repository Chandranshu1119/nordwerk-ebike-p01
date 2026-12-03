-- Material document items (stock movements) with header date and movement names.
-- Grain: scenario_id, mat_doc, item. quantity is signed: + into stock, - out of stock.

with items as (

    {{ scenario_rows('stg_mseg') }}

),

headers as (

    {{ scenario_rows('stg_mkpf') }}

),

movement_types as (

    select movement_type, movement_name, movement_category from {{ ref('movement_types') }}

)

select
    items.scenario_id,
    items.mat_doc,
    items.item,
    headers.posting_date,
    items.movement_type,
    coalesce(movement_types.movement_name, 'Unknown')       as movement_name,
    coalesce(movement_types.movement_category, 'Unknown')   as movement_category,
    items.sku_id,
    items.qty_signed                                        as quantity,
    items.value_eur,
    items.qty_signed > 0                                    as is_inbound,
    items.ref_doc_type,
    items.ref_doc,
    items.ref_item,
    headers.origin_change_id,
    items._dq_zero_quantity                                 as is_zero_quantity
from items
inner join headers
    on  headers.scenario_id = items.scenario_id
    and headers.mat_doc = items.mat_doc
left join movement_types
    on movement_types.movement_type = items.movement_type
