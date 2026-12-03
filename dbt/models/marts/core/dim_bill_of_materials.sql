-- Bill of materials: which components go into each material. Grain: parent_sku, component_sku.
select
    parent_sku,
    parent_description,
    component_sku,
    component_description,
    component_material_type,
    qty_per_parent,
    uom,
    valid_from,
    component_cost_per_parent_eur
from {{ ref('int_bill_of_materials') }}
