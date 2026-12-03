with source as (

    select * from {{ source('p01_raw', 'crhd') }}

),

typed as (

    select
        {{ stg_text('work_center_id') }}               as work_center_id,
        {{ stg_text('name') }}                         as name,
        {{ stg_number('n_machines', 0) }}              as n_machines,
        {{ stg_number('minutes_per_machine_day', 0) }} as minutes_per_machine_day,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(work_center_id, name, n_machines, minutes_per_machine_day) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
