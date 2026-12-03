-- Customer returns with the delivery they came from.
-- Grain: scenario_id, return_doc.

with returns as (

    {{ scenario_rows('stg_return') }}

),

delivery_items as (

    {{ scenario_rows('stg_lips') }}

)

select
    returns.scenario_id,
    returns.return_doc,
    returns.delivery,
    returns.delivery_item,
    returns.sales_order,
    returns.customer_id,
    returns.sku_id,
    returns.qty                                                          as returned_qty,
    returns.return_date,
    returns.reason                                                       as return_reason,
    returns.disposition,
    returns.disposition = 'SCRAP'                                        as is_scrapped,
    returns.credit_amount_eur,
    delivery_items.delivered_date,
    datediff('day', delivery_items.delivered_date, returns.return_date)  as days_after_delivery
from returns
left join delivery_items
    on  delivery_items.scenario_id = returns.scenario_id
    and delivery_items.delivery = returns.delivery
    and delivery_items.item = returns.delivery_item
