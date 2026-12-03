with source as (

    select * from {{ source('p01_raw', 'vbep') }}

),

typed as (

    select
        {{ stg_text('run_id') }}             as run_id,
        {{ stg_number('sales_order', 0) }}   as sales_order,
        {{ stg_number('item', 0) }}          as item,
        {{ stg_number('sched_line', 0) }}    as sched_line,
        {{ stg_number('confirmed_qty', 0) }} as confirmed_qty,
        {{ stg_date('confirmed_date') }}     as confirmed_date,
        {{ stg_date('created_on') }}         as created_on,
        {{ stg_text('atp_basis') }}          as atp_basis,
        {{ stg_number('delivered_qty', 0) }} as delivered_qty,
        {{ stg_number('cancel_qty', 0) }}    as cancel_qty,
        {{ stg_date('cancel_date') }}        as cancel_date,
        {{ stg_text('origin_change_id') }}   as origin_change_id,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, sales_order, item, sched_line, confirmed_qty, confirmed_date, created_on, atp_basis, delivered_qty, cancel_qty, cancel_date, origin_change_id) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
