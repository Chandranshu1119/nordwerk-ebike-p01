with source as (

    select * from {{ source('p01_raw', 'ekko') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                  as run_id,
        {{ stg_text('po_id') }}                   as po_id,
        {{ stg_text('supplier_id') }}             as supplier_id,
        {{ stg_date('po_date') }}                 as po_date,
        {{ stg_number('payment_terms_days', 0) }} as payment_terms_days,
        {{ stg_text('currency') }}                as currency,
        {{ stg_number('exchange_rate', 6) }}      as exchange_rate,
        {{ stg_text('origin_change_id') }}        as origin_change_id,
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
        hash(run_id, po_id, supplier_id, po_date, payment_terms_days, currency, exchange_rate, origin_change_id, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
