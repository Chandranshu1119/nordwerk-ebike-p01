with source as (

    select * from {{ source('p01_raw', 'runs') }}

),

typed as (

    select
        {{ stg_text('run_id') }}        as run_id,
        {{ stg_text('parent_run_id') }} as parent_run_id,
        {{ stg_date('branch_date') }}   as branch_date,
        {{ stg_text('change_id') }}     as change_id,
        {{ stg_text('levers') }}        as levers,
        {{ stg_text('description') }}   as description,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, parent_run_id, branch_date, change_id, levers, description) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
