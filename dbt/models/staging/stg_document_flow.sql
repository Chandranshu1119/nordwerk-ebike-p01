with source as (

    select * from {{ source('p01_raw', 'document_flow') }}

),

typed as (

    select
        {{ stg_text('run_id') }}         as run_id,
        {{ stg_text('pred_type') }}      as pred_type,
        {{ stg_number('pred_doc', 0) }}  as pred_doc,
        {{ stg_number('pred_item', 0) }} as pred_item,
        {{ stg_text('succ_type') }}      as succ_type,
        {{ stg_number('succ_doc', 0) }}  as succ_doc,
        {{ stg_number('succ_item', 0) }} as succ_item,
        {{ stg_text('sku_id') }}         as sku_id,
        {{ stg_number('qty', 6) }}       as qty,
        {{ stg_date('flow_date') }}      as flow_date,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, pred_type, pred_doc, pred_item, succ_type, succ_doc, succ_item, sku_id, qty, flow_date) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
