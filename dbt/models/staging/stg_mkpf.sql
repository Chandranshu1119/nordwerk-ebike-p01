with source as (

    select * from {{ source('p01_raw', 'mkpf') }}

),

typed as (

    select
        {{ stg_text('run_id') }}             as run_id,
        {{ stg_number('mat_doc', 0) }}       as mat_doc,
        {{ stg_date('posting_date') }}       as posting_date,
        {{ stg_number('movement_type', 0) }} as movement_type,
        {{ stg_text('ref_doc_type') }}       as ref_doc_type,
        {{ stg_text('ref_doc') }}            as ref_doc,
        {{ stg_text('origin_change_id') }}   as origin_change_id,
        {{ stg_text('created_by') }}         as created_by,
        {{ stg_text('created_time') }}       as created_time,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, mat_doc, posting_date, movement_type, ref_doc_type, ref_doc, origin_change_id, created_by, created_time) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
