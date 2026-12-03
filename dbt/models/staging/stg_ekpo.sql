with source as (

    select * from {{ source('p01_raw', 'ekpo') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                  as run_id,
        {{ stg_text('po_id') }}                   as po_id,
        {{ stg_number('item', 0) }}               as item,
        {{ stg_text('sku_id') }}                  as sku_id,
        {{ stg_number('qty', 0) }}                as qty,
        {{ stg_number('net_price_doc_ccy', 6) }}  as net_price_doc_ccy,
        {{ stg_text('currency') }}                as currency,
        {{ stg_number('net_price_eur', 6) }}      as net_price_eur,
        {{ stg_date('confirmed_delivery_date') }} as confirmed_delivery_date,
        {{ stg_text('pr_id') }}                   as pr_id,
        {{ stg_number('qty_received', 0) }}       as qty_received,
        {{ stg_date('first_receipt_date') }}      as first_receipt_date,
        {{ stg_date('last_receipt_date') }}       as last_receipt_date,
        {{ stg_number('expedited_flag', 0) }}     as expedited_flag,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, po_id, item, sku_id, qty, net_price_doc_ccy, currency, net_price_eur, confirmed_delivery_date, pr_id, qty_received, first_receipt_date, last_receipt_date, expedited_flag) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
