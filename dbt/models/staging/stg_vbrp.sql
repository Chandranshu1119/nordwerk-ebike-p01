with source as (

    select * from {{ source('p01_raw', 'vbrp') }}

),

typed as (

    select
        {{ stg_text('run_id') }}             as run_id,
        {{ stg_number('billing_doc', 0) }}   as billing_doc,
        {{ stg_number('item', 0) }}          as item,
        {{ stg_number('delivery', 0) }}      as delivery,
        {{ stg_number('delivery_item', 0) }} as delivery_item,
        {{ stg_text('sku_id') }}             as sku_id,
        {{ stg_number('qty', 0) }}           as qty,
        {{ stg_number('net_value_eur', 6) }} as net_value_eur,
        {{ stg_number('std_cost_eur', 6) }}  as std_cost_eur,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, billing_doc, item, delivery, delivery_item, sku_id, qty, net_value_eur, std_cost_eur) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
