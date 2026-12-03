with source as (

    select * from {{ source('p01_raw', 'return') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                 as run_id,
        {{ stg_number('return_doc', 0) }}        as return_doc,
        {{ stg_number('delivery', 0) }}          as delivery,
        {{ stg_number('delivery_item', 0) }}     as delivery_item,
        {{ stg_number('sales_order', 0) }}       as sales_order,
        {{ stg_text('customer_id') }}            as customer_id,
        {{ stg_text('sku_id') }}                 as sku_id,
        {{ stg_number('qty', 0) }}               as qty,
        {{ stg_date('return_date') }}            as return_date,
        {{ stg_text('reason') }}                 as reason,
        {{ stg_text('disposition') }}            as disposition,
        {{ stg_number('credit_amount_eur', 6) }} as credit_amount_eur,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, return_doc, delivery, delivery_item, sales_order, customer_id, sku_id, qty, return_date, reason, disposition, credit_amount_eur) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
