with source as (

    select * from {{ source('p01_raw', 'mard_snapshot') }}

),

typed as (

    select
        {{ stg_text('run_id') }}               as run_id,
        {{ stg_date('snapshot_date') }}        as snapshot_date,
        {{ stg_text('sku_id') }}               as sku_id,
        {{ stg_number('on_hand_qty', 6) }}     as on_hand_qty,
        {{ stg_number('value_eur', 6) }}       as value_eur,
        {{ stg_number('open_sales_qty', 0) }}  as open_sales_qty,
        {{ stg_number('open_supply_qty', 0) }} as open_supply_qty,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, snapshot_date, sku_id, on_hand_qty, value_eur, open_sales_qty, open_supply_qty) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
