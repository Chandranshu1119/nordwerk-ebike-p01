with source as (

    select * from {{ source('p01_raw', 'mara') }}

),

typed as (

    select
        {{ stg_text('sku_id') }}                             as sku_id,
        {{ stg_text('description') }}                        as description,
        {{ stg_text('material_type') }}                      as material_type,
        {{ stg_text('procurement_type') }}                   as procurement_type,
        {{ stg_text('product_family') }}                     as product_family,
        {{ stg_text('uom') }}                                as uom,
        {{ stg_number('std_cost_eur', 6) }}                  as std_cost_eur,
        {{ stg_number('list_price_eur', 6) }}                as list_price_eur,
        {{ stg_number('is_sellable', 0) }}                   as is_sellable,
        {{ stg_number('is_spare_part', 0) }}                 as is_spare_part,
        {{ stg_text('supplier_id') }}                        as supplier_id,
        {{ stg_number('moq_or_lot_size', 0) }}               as moq_or_lot_size,
        {{ stg_number('planned_lead_time_days_master', 0) }} as planned_lead_time_days_master,
        {{ stg_text('routing_group') }}                      as routing_group,
        {{ stg_number('low_level_code', 0) }}                as low_level_code,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(sku_id, description, material_type, procurement_type, product_family, uom, std_cost_eur, list_price_eur, is_sellable, is_spare_part, supplier_id, moq_or_lot_size, planned_lead_time_days_master, routing_group, low_level_code) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    false as _is_parent_copy
from hashed
