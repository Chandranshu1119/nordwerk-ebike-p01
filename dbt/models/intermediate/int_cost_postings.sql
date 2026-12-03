-- Operational cost postings (penalties, freight, scrap, holding, variances).
-- Grain: scenario_id, posting_id. Single source for scenario costs: late-delivery
-- penalties here equal the late-delivery credit memos, so do not add both.

select
    scenario_id,
    posting_id,
    posting_date,
    cost_type,
    case
        when cost_type in ('PENALTY', 'RUSH_FREIGHT', 'EXPEDITE_FREIGHT', 'RUSH_PREMIUM') then 'Service recovery'
        when cost_type in ('SCRAP', 'RETURN_SCRAP')                                      then 'Quality'
        when cost_type = 'HOLDING'                                                        then 'Inventory holding'
        when cost_type = 'EXTRA_SHIFT'                                                    then 'Capacity'
        when cost_type in ('PURCHASE_PRICE_VARIANCE', 'FX_DIFFERENCE', 'INVENTORY_DIFFERENCE') then 'Variances'
        else 'Other'
    end                  as cost_group,
    amount_eur,
    sku_id,
    supplier_id,
    customer_id,
    ref_doc_type,
    ref_doc,
    origin_change_id
from ({{ scenario_rows('stg_cost_posting') }})
