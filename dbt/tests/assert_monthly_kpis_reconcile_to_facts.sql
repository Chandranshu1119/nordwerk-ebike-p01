-- The monthly scorecard must add up to the facts it is built from, per scenario.
with monthly as (
    select
        scenario_id,
        sum(revenue_eur)                as revenue_eur,
        sum(total_operational_cost_eur) as operational_cost_eur,
        sum(service_lines)              as service_lines,
        sum(order_lines)                as order_lines
    from {{ ref('mart_scenario_kpis_monthly') }}
    group by 1
),
facts as (
    select
        s.scenario_id,
        (select sum(revenue_eur) from {{ ref('fct_billing_items') }} b where b.scenario_id = s.scenario_id)   as revenue_eur,
        (select sum(amount_eur) from {{ ref('fct_cost_postings') }} c where c.scenario_id = s.scenario_id)    as operational_cost_eur,
        (select count_if(is_service_measured) from {{ ref('fct_sales_order_lines') }} l where l.scenario_id = s.scenario_id) as service_lines,
        (select count(*) from {{ ref('fct_sales_order_lines') }} l where l.scenario_id = s.scenario_id)       as order_lines
    from {{ ref('dim_scenario') }} s
)
select facts.*, monthly.revenue_eur as monthly_revenue, monthly.operational_cost_eur as monthly_cost,
       monthly.service_lines as monthly_service_lines, monthly.order_lines as monthly_order_lines
from facts
left join monthly on monthly.scenario_id = facts.scenario_id
where abs(coalesce(facts.revenue_eur, 0) - coalesce(monthly.revenue_eur, 0)) > 1
   or abs(coalesce(facts.operational_cost_eur, 0) - coalesce(monthly.operational_cost_eur, 0)) > 1
   or coalesce(facts.service_lines, 0) <> coalesce(monthly.service_lines, 0)
   or coalesce(facts.order_lines, 0) <> coalesce(monthly.order_lines, 0)
