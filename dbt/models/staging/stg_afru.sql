with source as (

    select * from {{ source('p01_raw', 'afru') }}

),

typed as (

    select
        {{ stg_text('run_id') }}          as run_id,
        {{ stg_text('conf_id') }}         as conf_id,
        {{ stg_number('prod_order', 0) }} as prod_order,
        {{ stg_text('op_no') }}           as op_no,
        {{ stg_text('work_center_id') }}  as work_center_id,
        {{ stg_text('machine_id') }}      as machine_id,
        {{ stg_date('confirm_date') }}    as confirm_date,
        {{ stg_number('minutes', 0) }}    as minutes,
        {{ stg_number('yield_qty', 0) }}  as yield_qty,
        {{ stg_number('scrap_qty', 0) }}  as scrap_qty,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, conf_id, prod_order, op_no, work_center_id, machine_id, confirm_date, minutes, yield_qty, scrap_qty) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (minutes < 0 or yield_qty < 0 or scrap_qty < 0) as _dq_negative_value
from hashed
