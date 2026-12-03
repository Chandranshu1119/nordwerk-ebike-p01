-- Revenue in fct_billing_items must equal the billing header totals in staging, per scenario.
with items as (
    select scenario_id, sum(revenue_eur) as revenue_eur
    from {{ ref('fct_billing_items') }}
    group by 1
),
headers as (
    select _src_run_id as scenario_id, sum(net_value_eur) as revenue_eur
    from {{ ref('stg_vbrk') }}
    where _src_run_id <> 'master' and not _is_exact_duplicate
    group by 1
)
select headers.scenario_id, headers.revenue_eur as header_revenue, items.revenue_eur as item_revenue
from headers
full outer join items on items.scenario_id = headers.scenario_id
where abs(coalesce(headers.revenue_eur, 0) - coalesce(items.revenue_eur, 0)) > 1
