with source as (

    select * from {{ source('p01_raw', 'exchange_rates') }}

),

typed as (

    select
        {{ stg_date('date') }}          as date,
        {{ stg_text('from_currency') }} as from_currency,
        {{ stg_text('to_currency') }}   as to_currency,
        {{ stg_number('rate', 6) }}     as rate,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(date, from_currency, to_currency, rate) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
