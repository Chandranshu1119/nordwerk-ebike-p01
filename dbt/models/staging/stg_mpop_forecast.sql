with source as (

    select * from {{ source('p01_raw', 'mpop_forecast') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                as run_id,
        {{ stg_text('forecast_run_id') }}       as forecast_run_id,
        {{ stg_text('sku_id') }}                as sku_id,
        {{ stg_date('week_start') }}            as week_start,
        {{ stg_number('rate_per_workday', 6) }} as rate_per_workday,
        {{ stg_text('method') }}                as method,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, forecast_run_id, sku_id, week_start, rate_per_workday, method) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
