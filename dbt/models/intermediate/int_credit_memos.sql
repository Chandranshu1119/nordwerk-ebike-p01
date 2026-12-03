-- Credit memos to customers: late-delivery penalties and return credits.
-- Grain: scenario_id, credit_doc. Penalties are also cost postings (PENALTY):
-- use fct_cost_postings for scenario cost totals, this model for the customer view.

select
    scenario_id,
    credit_doc,
    billing_doc,
    delivery,
    delivery_item,
    customer_id,
    sku_id,
    credit_date,
    amount_eur,
    reason                               as credit_reason,
    reason = 'LATE_DELIVERY_PENALTY'     as is_late_delivery_penalty,
    days_late
from ({{ scenario_rows('stg_credit_memo') }})
