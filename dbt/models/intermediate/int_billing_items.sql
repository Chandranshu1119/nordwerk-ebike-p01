-- Billing document item: revenue, standard cost and gross margin.
-- Grain: scenario_id, billing_doc, item.

with items as (

    {{ scenario_rows('stg_vbrp') }}

),

headers as (

    {{ scenario_rows('stg_vbrk') }}

)

select
    items.scenario_id,
    items.billing_doc,
    items.item,
    headers.doc_type,
    headers.billing_date,
    headers.due_date,
    headers.customer_id,
    items.delivery,
    items.delivery_item,
    items.sku_id,
    items.qty                                        as billed_qty,
    items.net_value_eur                              as revenue_eur,
    items.std_cost_eur                               as unit_std_cost_eur,
    items.qty * items.std_cost_eur                   as cost_of_sales_eur,
    items.net_value_eur - items.qty * items.std_cost_eur as gross_margin_eur
from items
inner join headers
    on  headers.scenario_id = items.scenario_id
    and headers.billing_doc = items.billing_doc
