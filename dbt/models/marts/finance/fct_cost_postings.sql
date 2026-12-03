-- Operational cost postings. Grain: scenario_id, posting_id.
-- Single source for scenario costs: late-delivery penalties equal the credit memos.
select
    scenario_id,
    posting_id,
    posting_date,
    date_trunc('month', posting_date)::date    as posting_month,
    cost_type,
    cost_group,
    amount_eur,
    sku_id,
    supplier_id,
    customer_id,
    ref_doc_type,
    ref_doc
from {{ ref('int_cost_postings') }}
