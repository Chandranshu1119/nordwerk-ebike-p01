with source as (

    select * from {{ source('p01_raw', 'stpo') }}

),

typed as (

    select
        {{ stg_text('parent_sku') }}          as parent_sku,
        {{ stg_text('component_sku') }}       as component_sku,
        {{ stg_number('qty_per_parent', 6) }} as qty_per_parent,
        {{ stg_text('uom') }}                 as uom,
        {{ stg_date('valid_from') }}          as valid_from,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(parent_sku, component_sku, qty_per_parent, uom, valid_from) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
