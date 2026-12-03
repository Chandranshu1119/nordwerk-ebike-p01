with source as (

    select * from {{ source('p01_raw', 'lfa1') }}

),

typed as (

    select
        {{ stg_text('supplier_id') }}                       as supplier_id,
        {{ stg_text('name') }}                              as name,
        {{ stg_text('role') }}                              as role,
        {{ stg_text('country') }}                           as country,
        {{ stg_text('currency') }}                          as currency,
        {{ stg_number('payment_terms_days', 0) }}           as payment_terms_days,
        {{ stg_number('master_planned_delivery_days', 0) }} as master_planned_delivery_days,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(supplier_id, name, role, country, currency, payment_terms_days, master_planned_delivery_days) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
