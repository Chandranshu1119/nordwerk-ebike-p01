with source as (

    select * from {{ source('p01_raw', 'plpo') }}

),

typed as (

    select
        {{ stg_text('sku_id') }}                as sku_id,
        {{ stg_text('op_no') }}                 as op_no,
        {{ stg_text('work_center_id') }}        as work_center_id,
        {{ stg_number('minutes_per_unit', 0) }} as minutes_per_unit,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(sku_id, op_no, work_center_id, minutes_per_unit) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
