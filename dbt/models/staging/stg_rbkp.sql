with source as (

    select * from {{ source('p01_raw', 'rbkp') }}

),

typed as (

    select
        {{ stg_text('run_id') }}              as run_id,
        {{ stg_number('invoice_doc', 0) }}    as invoice_doc,
        {{ stg_text('po_id') }}               as po_id,
        {{ stg_number('po_item', 0) }}        as po_item,
        {{ stg_number('gr_mat_doc', 0) }}     as gr_mat_doc,
        {{ stg_text('supplier_id') }}         as supplier_id,
        {{ stg_text('sku_id') }}              as sku_id,
        {{ stg_date('invoice_date') }}        as invoice_date,
        {{ stg_date('posting_date') }}        as posting_date,
        {{ stg_number('qty', 0) }}            as qty,
        {{ stg_text('currency') }}            as currency,
        {{ stg_number('amount_doc_ccy', 6) }} as amount_doc_ccy,
        {{ stg_number('exchange_rate', 6) }}  as exchange_rate,
        {{ stg_number('amount_eur', 6) }}     as amount_eur,
        {{ stg_text('status') }}              as status,
        {{ stg_date('due_date') }}            as due_date,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, invoice_doc, po_id, po_item, gr_mat_doc, supplier_id, sku_id, invoice_date, posting_date, qty, currency, amount_doc_ccy, exchange_rate, amount_eur, status, due_date) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy,
    (row_number() over (partition by run_id, invoice_doc, _src_file order by _loaded_at) > 1) as _dq_duplicate_doc
from hashed
