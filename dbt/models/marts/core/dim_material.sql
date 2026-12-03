-- Material dimension: bikes and spare parts, assemblies, purchased components.
select
    sku_id,
    description            as material_description,
    material_type,
    material_type_name,
    procurement_type,
    procurement_type_name,
    product_family,
    uom,
    std_cost_eur,
    master_list_price_eur,
    current_list_price_eur,
    is_sellable,
    is_spare_part,
    supplier_id            as main_supplier_id,
    moq_or_lot_size,
    planned_lead_time_days_master,
    routing_group,
    low_level_code
from {{ ref('int_materials') }}
