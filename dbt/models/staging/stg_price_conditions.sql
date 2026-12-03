with source as (

    select * from {{ source('p01_raw', 'price_conditions') }}

),

typed as (

    select
        {{ stg_text('sku_id') }}              as sku_id,
        {{ stg_date('valid_from') }}          as valid_from,
        {{ stg_number('list_price_eur', 6) }} as list_price_eur,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(sku_id, valid_from, list_price_eur) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
