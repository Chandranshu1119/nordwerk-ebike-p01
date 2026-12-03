with source as (

    select * from {{ source('p01_raw', 'credit_memo') }}

),

typed as (

    select
        {{ stg_text('run_id') }}             as run_id,
        {{ stg_number('credit_doc', 0) }}    as credit_doc,
        {{ stg_number('billing_doc', 0) }}   as billing_doc,
        {{ stg_number('delivery', 0) }}      as delivery,
        {{ stg_number('delivery_item', 0) }} as delivery_item,
        {{ stg_text('customer_id') }}        as customer_id,
        {{ stg_text('sku_id') }}             as sku_id,
        {{ stg_date('credit_date') }}        as credit_date,
        {{ stg_number('amount_eur', 6) }}    as amount_eur,
        {{ stg_text('reason') }}             as reason,
        {{ stg_number('days_late', 0) }}     as days_late,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, credit_doc, billing_doc, delivery, delivery_item, customer_id, sku_id, credit_date, amount_eur, reason, days_late) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
