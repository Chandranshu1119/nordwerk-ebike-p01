with source as (

    select * from {{ source('p01_raw', 'vbrk') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                  as run_id,
        {{ stg_number('billing_doc', 0) }}        as billing_doc,
        {{ stg_text('doc_type') }}                as doc_type,
        {{ stg_number('delivery', 0) }}           as delivery,
        {{ stg_text('customer_id') }}             as customer_id,
        {{ stg_date('billing_date') }}            as billing_date,
        {{ stg_number('net_value_eur', 6) }}      as net_value_eur,
        {{ stg_number('payment_terms_days', 0) }} as payment_terms_days,
        {{ stg_date('due_date') }}                as due_date,
        {{ stg_text('created_by') }}              as created_by,
        {{ stg_text('created_time') }}            as created_time,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, billing_doc, doc_type, delivery, customer_id, billing_date, net_value_eur, payment_terms_days, due_date, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (due_date < billing_date) as _dq_date_sequence
from hashed
