with source as (

    select * from {{ source('p01_raw', 'dim_date') }}

),

typed as (

    select
        {{ stg_date('date') }}            as date,
        {{ stg_number('year', 0) }}       as year,
        {{ stg_number('month', 0) }}      as month,
        {{ stg_date('iso_week_start') }}  as iso_week_start,
        {{ stg_number('weekday', 0) }}    as weekday,
        {{ stg_number('is_workday', 0) }} as is_workday,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(date, year, month, iso_week_start, weekday, is_workday) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
