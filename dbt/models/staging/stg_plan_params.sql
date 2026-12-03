with source as (

    select * from {{ source('p01_raw', 'plan_params') }}

),

typed as (

    select
        {{ stg_text('run_id') }}     as run_id,
        {{ stg_text('scope') }}      as scope,
        {{ stg_text('scope_id') }}   as scope_id,
        {{ stg_text('param_name') }} as param_name,
        {{ stg_text('value') }}      as value,
        {{ stg_date('valid_from') }} as valid_from,
        {{ stg_text('valid_to') }}   as valid_to,
        {{ stg_text('change_id') }}  as change_id,
        {{ stg_text('changed_by') }} as changed_by,
        {{ stg_text('comment') }}    as comment,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, scope, scope_id, param_name, value, valid_from, valid_to, change_id, changed_by, comment) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
