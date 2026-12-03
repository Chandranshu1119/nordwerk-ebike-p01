with source as (

    select * from {{ source('p01_raw', 'vendor_payment') }}

),

typed as (

    select
        {{ stg_text('run_id') }}              as run_id,
        {{ stg_number('payment_doc', 0) }}    as payment_doc,
        {{ stg_number('invoice_doc', 0) }}    as invoice_doc,
        {{ stg_text('supplier_id') }}         as supplier_id,
        {{ stg_date('payment_date') }}        as payment_date,
        {{ stg_text('currency') }}            as currency,
        {{ stg_number('amount_doc_ccy', 6) }} as amount_doc_ccy,
        {{ stg_number('exchange_rate', 6) }}  as exchange_rate,
        {{ stg_number('amount_eur', 6) }}     as amount_eur,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, payment_doc, invoice_doc, supplier_id, payment_date, currency, amount_doc_ccy, exchange_rate, amount_eur) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
