with source as (

    select * from {{ source('p01_raw', 'likp') }}

),

typed as (

    select
        {{ stg_text('run_id') }}            as run_id,
        {{ stg_number('delivery', 0) }}     as delivery,
        {{ stg_number('sales_order', 0) }}  as sales_order,
        {{ stg_text('customer_id') }}       as customer_id,
        {{ stg_date('goods_issue_date') }}  as goods_issue_date,
        {{ stg_number('express_flag', 0) }} as express_flag,
        {{ stg_text('origin_change_id') }}  as origin_change_id,
        {{ stg_text('created_by') }}        as created_by,
        {{ stg_text('created_time') }}      as created_time,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, delivery, sales_order, customer_id, goods_issue_date, express_flag, origin_change_id, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (created_time is not null and try_to_time(created_time) is null) as _dq_invalid_time
from hashed
