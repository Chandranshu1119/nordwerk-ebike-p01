-- Outbound delivery item against the promise given to the customer.
-- Grain: scenario_id, delivery, item.

with items as (

    {{ scenario_rows('stg_lips') }}

),

headers as (

    {{ scenario_rows('stg_likp') }}

)

select
    items.scenario_id,
    items.delivery,
    items.item,
    items.sales_order,
    items.so_item,
    items.sched_line,
    headers.customer_id,
    items.sku_id,
    items.qty                                                     as delivered_qty,
    items.promise_date,
    items.goods_issue_date,
    items.delivered_date,
    headers.express_flag = 1                                      as is_express,
    datediff('day', items.goods_issue_date, items.delivered_date) as transit_days,
    -- Recomputed from the dates; the extract's delay_days disagrees on a few rows.
    datediff('day', items.promise_date, items.delivered_date)     as delay_days,
    items.delivered_date <= items.promise_date                    as is_on_time,
    items._dq_date_sequence                                       as has_date_sequence_issue
from items
inner join headers
    on  headers.scenario_id = items.scenario_id
    and headers.delivery = items.delivery
