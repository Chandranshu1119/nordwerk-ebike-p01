-- Customer credit memos (late-delivery penalties, return credits). Grain: scenario_id, credit_doc.
-- Penalties are also in fct_cost_postings: do not add the two together.
select
    scenario_id,
    credit_doc,
    billing_doc,
    delivery,
    delivery_item,
    customer_id,
    sku_id,
    credit_date,
    date_trunc('month', credit_date)::date     as credit_month,
    amount_eur,
    credit_reason,
    is_late_delivery_penalty,
    days_late
from {{ ref('int_credit_memos') }}
