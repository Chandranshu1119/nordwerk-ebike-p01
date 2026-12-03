-- Bill of materials: components per parent material, with both descriptions.
-- Grain: parent_sku, component_sku.

with bom as (

    {{ master_rows('stg_stpo') }}

),

materials as (

    {{ master_rows('stg_mara') }}

)

select
    bom.parent_sku,
    parents.description          as parent_description,
    bom.component_sku,
    components.description       as component_description,
    components.material_type     as component_material_type,
    bom.qty_per_parent,
    bom.uom,
    bom.valid_from,
    round(components.std_cost_eur * bom.qty_per_parent, 6) as component_cost_per_parent_eur
from bom
left join materials as parents
    on parents.sku_id = bom.parent_sku
left join materials as components
    on components.sku_id = bom.component_sku
