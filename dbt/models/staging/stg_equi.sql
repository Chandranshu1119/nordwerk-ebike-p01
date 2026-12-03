with source as (

    select * from {{ source('p01_raw', 'equi') }}

),

typed as (

    select
        {{ stg_text('machine_id') }}     as machine_id,
        {{ stg_text('work_center_id') }} as work_center_id,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(machine_id, work_center_id) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
