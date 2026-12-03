-- Outbound delivery items against the promise date. Grain: scenario_id, delivery, item.
select
    scenario_id,
    delivery,
    item,
    sales_order,
    so_item,
    customer_id,
    sku_id,
    delivered_qty,
    promise_date,
    goods_issue_date,
    delivered_date,
    date_trunc('month', delivered_date)::date  as delivered_month,
    is_express,
    transit_days,
    delay_days,
    is_on_time,
    has_date_sequence_issue
from {{ ref('int_delivery_items') }}
