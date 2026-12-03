with source as (

    select * from {{ source('p01_raw', 'customer_payment') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                 as run_id,
        {{ stg_number('payment_doc', 0) }}       as payment_doc,
        {{ stg_number('billing_doc', 0) }}       as billing_doc,
        {{ stg_text('customer_id') }}            as customer_id,
        {{ stg_date('payment_date') }}           as payment_date,
        {{ stg_number('amount_eur', 6) }}        as amount_eur,
        {{ stg_number('disputed_flag', 0) }}     as disputed_flag,
        {{ stg_number('days_beyond_terms', 0) }} as days_beyond_terms,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, payment_doc, billing_doc, customer_id, payment_date, amount_eur, disputed_flag, days_beyond_terms) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (amount_eur is null) as _dq_missing_amount
from hashed
