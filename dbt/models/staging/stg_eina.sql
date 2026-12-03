with source as (

    select * from {{ source('p01_raw', 'eina') }}

),

typed as (

    select
        {{ stg_text('supplier_id') }}                as supplier_id,
        {{ stg_text('sku_id') }}                     as sku_id,
        {{ stg_number('planned_delivery_days', 0) }} as planned_delivery_days,
        {{ stg_number('moq', 0) }}                   as moq,
        {{ stg_number('net_price_eur', 6) }}         as net_price_eur,
        {{ stg_date('valid_from') }}                 as valid_from,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(supplier_id, sku_id, planned_delivery_days, moq, net_price_eur, valid_from) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
