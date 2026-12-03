with source as (

    select * from {{ source('p01_raw', 'lips') }}

),

typed as (

    select
        {{ stg_text('run_id') }}           as run_id,
        {{ stg_number('delivery', 0) }}    as delivery,
        {{ stg_number('item', 0) }}        as item,
        {{ stg_number('sales_order', 0) }} as sales_order,
        {{ stg_number('so_item', 0) }}     as so_item,
        {{ stg_number('sched_line', 0) }}  as sched_line,
        {{ stg_text('sku_id') }}           as sku_id,
        {{ stg_number('qty', 0) }}         as qty,
        {{ stg_date('promise_date') }}     as promise_date,
        {{ stg_date('goods_issue_date') }} as goods_issue_date,
        {{ stg_date('delivered_date') }}   as delivered_date,
        {{ stg_number('delay_days', 0) }}  as delay_days,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, delivery, item, sales_order, so_item, sched_line, sku_id, qty, promise_date, goods_issue_date, delivered_date, delay_days) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (delivered_date < goods_issue_date) as _dq_date_sequence
from hashed
