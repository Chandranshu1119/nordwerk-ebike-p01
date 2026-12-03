with source as (

    select * from {{ source('p01_raw', 'mseg') }}

),

typed as (

    select
        {{ stg_text('run_id') }}             as run_id,
        {{ stg_number('mat_doc', 0) }}       as mat_doc,
        {{ stg_number('item', 0) }}          as item,
        {{ stg_text('sku_id') }}             as sku_id,
        {{ stg_number('qty_signed', 6) }}    as qty_signed,
        {{ stg_number('value_eur', 6) }}     as value_eur,
        {{ stg_number('movement_type', 0) }} as movement_type,
        {{ stg_text('ref_doc_type') }}       as ref_doc_type,
        {{ stg_text('ref_doc') }}            as ref_doc,
        {{ stg_number('ref_item', 0) }}      as ref_item,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, mat_doc, item, sku_id, qty_signed, value_eur, movement_type, ref_doc_type, ref_doc, ref_item) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (qty_signed = 0) as _dq_zero_quantity
from hashed
