with source as (

    select * from {{ source('p01_raw', 'vbap') }}

),

typed as (

    select
        {{ stg_text('run_id') }}               as run_id,
        {{ stg_number('sales_order', 0) }}     as sales_order,
        {{ stg_number('item', 0) }}            as item,
        {{ stg_text('sku_id') }}               as sku_id,
        {{ stg_number('qty', 0) }}             as qty,
        {{ stg_number('net_price_eur', 6) }}   as net_price_eur,
        {{ stg_date('requested_date') }}       as requested_date,
        {{ stg_date('offered_promise_date') }} as offered_promise_date,
        {{ stg_text('rejection_reason') }}     as rejection_reason,
        {{ stg_number('lost_qty', 0) }}        as lost_qty,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, sales_order, item, sku_id, qty, net_price_eur, requested_date, offered_promise_date, rejection_reason, lost_qty) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
