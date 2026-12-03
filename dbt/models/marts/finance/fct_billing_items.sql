-- Billing items: revenue, cost of sales, gross margin. Grain: scenario_id, billing_doc, item.
select
    scenario_id,
    billing_doc,
    item,
    billing_date,
    date_trunc('month', billing_date)::date    as billing_month,
    due_date,
    customer_id,
    sku_id,
    delivery,
    delivery_item,
    billed_qty,
    revenue_eur,
    unit_std_cost_eur,
    cost_of_sales_eur,
    gross_margin_eur
from {{ ref('int_billing_items') }}
