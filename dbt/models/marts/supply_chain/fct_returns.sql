-- Customer returns. Grain: scenario_id, return_doc.
select
    scenario_id,
    return_doc,
    delivery,
    delivery_item,
    sales_order,
    customer_id,
    sku_id,
    returned_qty,
    return_date,
    date_trunc('month', return_date)::date     as return_month,
    return_reason,
    disposition,
    is_scrapped,
    credit_amount_eur,
    delivered_date,
    days_after_delivery
from {{ ref('int_returns') }}
