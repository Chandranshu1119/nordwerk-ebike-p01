with source as (

    select * from {{ source('p01_raw', 'cost_posting') }}

),

typed as (

    select
        {{ stg_text('run_id') }}           as run_id,
        {{ stg_text('posting_id') }}       as posting_id,
        {{ stg_date('posting_date') }}     as posting_date,
        {{ stg_text('cost_type') }}        as cost_type,
        {{ stg_number('amount_eur', 6) }}  as amount_eur,
        {{ stg_text('sku_id') }}           as sku_id,
        {{ stg_text('supplier_id') }}      as supplier_id,
        {{ stg_text('customer_id') }}      as customer_id,
        {{ stg_text('ref_doc_type') }}     as ref_doc_type,
        {{ stg_text('ref_doc') }}          as ref_doc,
        {{ stg_text('origin_change_id') }} as origin_change_id,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, posting_id, posting_date, cost_type, amount_eur, sku_id, supplier_id, customer_id, ref_doc_type, ref_doc, origin_change_id) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
