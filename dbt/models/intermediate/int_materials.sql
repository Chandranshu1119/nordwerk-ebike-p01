with materials as (

    {{ master_rows('stg_mara') }}

),

current_prices as (

    select sku_id, list_price_eur
    from ({{ master_rows('stg_price_conditions') }})
    qualify row_number() over (partition by sku_id order by valid_from desc) = 1

)

select
    materials.sku_id,
    materials.description,
    materials.material_type,
    case materials.material_type
        when 'FERT' then 'Finished bike or spare part'
        when 'HALB' then 'Semi-finished assembly'
        when 'ROH'  then 'Purchased component'
    end                                                       as material_type_name,
    materials.procurement_type,
    case materials.procurement_type when 'E' then 'In-house' when 'F' then 'Purchased' end as procurement_type_name,
    materials.product_family,
    materials.uom,
    materials.std_cost_eur,
    materials.list_price_eur                                  as master_list_price_eur,
    current_prices.list_price_eur                             as current_list_price_eur,
    materials.is_sellable = 1                                 as is_sellable,
    materials.is_spare_part = 1                               as is_spare_part,
    materials.supplier_id,
    materials.moq_or_lot_size,
    materials.planned_lead_time_days_master,
    materials.routing_group,
    materials.low_level_code
from materials
left join current_prices
    on current_prices.sku_id = materials.sku_id
