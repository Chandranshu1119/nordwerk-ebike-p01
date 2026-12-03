with source as (

    select * from {{ source('p01_raw', 'kna1') }}

),

typed as (

    select
        {{ stg_text('customer_id') }}                   as customer_id,
        {{ stg_text('name') }}                          as name,
        {{ stg_text('city') }}                          as city,
        {{ stg_text('region') }}                        as region,
        {{ stg_text('country') }}                       as country,
        {{ stg_text('size_class') }}                    as size_class,
        {{ stg_number('customer_since', 0) }}           as customer_since,
        {{ stg_number('payment_terms_days', 0) }}       as payment_terms_days,
        {{ stg_number('discount_pct', 6) }}             as discount_pct,
        {{ stg_number('complete_delivery_flag', 0) }}   as complete_delivery_flag,
        {{ stg_number('carrier_days_base', 0) }}        as carrier_days_base,
        {{ stg_number('requested_lead_days_mean', 0) }} as requested_lead_days_mean,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(customer_id, name, city, region, country, size_class, customer_since, payment_terms_days, discount_pct, complete_delivery_flag, carrier_days_base, requested_lead_days_mean) as _row_hash
    from typed

)

select
    * replace (upper(region) as region),
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy,
    (row_number() over (partition by lower(trim(name)), city order by customer_id) > 1) as _dq_duplicate_entity
from hashed
