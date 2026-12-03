with source as (

    select * from {{ source('p01_raw', 'eban') }}

),

typed as (

    select
        {{ stg_text('run_id') }}           as run_id,
        {{ stg_text('pr_id') }}            as pr_id,
        {{ stg_text('sku_id') }}           as sku_id,
        {{ stg_number('qty', 0) }}         as qty,
        {{ stg_date('created_on') }}       as created_on,
        {{ stg_text('mrp_run_id') }}       as mrp_run_id,
        {{ stg_text('forecast_run_id') }}  as forecast_run_id,
        {{ stg_text('po_id') }}            as po_id,
        {{ stg_text('origin_change_id') }} as origin_change_id,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, pr_id, sku_id, qty, created_on, mrp_run_id, forecast_run_id, po_id, origin_change_id) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
