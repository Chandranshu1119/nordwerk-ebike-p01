with source as (

    select * from {{ source('p01_raw', 'vbak') }}

),

typed as (

    select
        {{ stg_text('run_id') }}           as run_id,
        {{ stg_number('sales_order', 0) }} as sales_order,
        {{ stg_date('order_date') }}       as order_date,
        {{ stg_text('customer_id') }}      as customer_id,
        {{ stg_text('order_type') }}       as order_type,
        {{ stg_number('rush_flag', 0) }}   as rush_flag,
        {{ stg_number('promo_flag', 0) }}  as promo_flag,
        {{ stg_number('n_items', 0) }}     as n_items,
        {{ stg_text('created_by') }}       as created_by,
        {{ stg_text('created_time') }}     as created_time,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, sales_order, order_date, customer_id, order_type, rush_flag, promo_flag, n_items, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
