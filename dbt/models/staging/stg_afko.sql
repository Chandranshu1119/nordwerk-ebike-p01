with source as (

    select * from {{ source('p01_raw', 'afko') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                    as run_id,
        {{ stg_number('prod_order', 0) }}           as prod_order,
        {{ stg_text('sku_id') }}                    as sku_id,
        {{ stg_number('qty_planned', 0) }}          as qty_planned,
        {{ stg_number('qty_delivered', 0) }}        as qty_delivered,
        {{ stg_number('qty_scrap', 0) }}            as qty_scrap,
        {{ stg_date('created_date') }}              as created_date,
        {{ stg_date('release_date') }}              as release_date,
        {{ stg_date('finish_date') }}               as finish_date,
        {{ stg_number('planned_lt_days', 0) }}      as planned_lt_days,
        {{ stg_text('status') }}                    as status,
        {{ stg_number('wait_days_components', 0) }} as wait_days_components,
        {{ stg_text('blocking_skus') }}             as blocking_skus,
        {{ stg_number('priority_flag', 0) }}        as priority_flag,
        {{ stg_number('rush_sales_order', 0) }}     as rush_sales_order,
        {{ stg_text('mrp_run_id') }}                as mrp_run_id,
        {{ stg_text('forecast_run_id') }}           as forecast_run_id,
        {{ stg_text('origin_change_id') }}          as origin_change_id,
        {{ stg_text('created_by') }}                as created_by,
        {{ stg_text('created_time') }}              as created_time,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, prod_order, sku_id, qty_planned, qty_delivered, qty_scrap, created_date, release_date, finish_date, planned_lt_days, status, wait_days_components, blocking_skus, priority_flag, rush_sales_order, mrp_run_id, forecast_run_id, origin_change_id, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
