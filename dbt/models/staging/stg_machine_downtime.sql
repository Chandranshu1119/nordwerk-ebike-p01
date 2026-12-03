with source as (

    select * from {{ source('p01_raw', 'machine_downtime') }}

),

typed as (

    select
        {{ stg_text('run_id') }}         as run_id,
        {{ stg_text('event_id') }}       as event_id,
        {{ stg_text('machine_id') }}     as machine_id,
        {{ stg_text('work_center_id') }} as work_center_id,
        {{ stg_date('event_date') }}     as event_date,
        {{ stg_number('minutes', 0) }}   as minutes,
        {{ stg_text('event_type') }}     as event_type,
        {{ stg_text('reason') }}         as reason,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, event_id, machine_id, work_center_id, event_date, minutes, event_type, reason) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
