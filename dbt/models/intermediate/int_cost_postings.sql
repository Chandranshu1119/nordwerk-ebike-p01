-- Operational cost postings (penalties, freight, scrap, holding, variances).
-- Grain: scenario_id, posting_id. Single source for scenario costs: late-delivery
-- penalties here equal the late-delivery credit memos, so do not add both.
-- cost_group comes from the seed cost_types (reference data, not code).

with postings as (

    {{ scenario_rows('stg_cost_posting') }}

),

cost_types as (

    select cost_type, cost_group from {{ ref('cost_types') }}

)

select
    postings.scenario_id,
    postings.posting_id,
    postings.posting_date,
    postings.cost_type,
    -- An unmapped type shows as 'Other' and fails the accepted_values test on the fact.
    coalesce(cost_types.cost_group, 'Other')   as cost_group,
    postings.amount_eur,
    postings.sku_id,
    postings.supplier_id,
    postings.customer_id,
    postings.ref_doc_type,
    postings.ref_doc,
    postings.origin_change_id
from postings
left join cost_types
    on cost_types.cost_type = postings.cost_type
