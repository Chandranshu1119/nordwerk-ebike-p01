-- Scenario scorecard per calendar month. Each measure is stored as an additive
-- numerator/denominator so rates can be re-aggregated over any period; the
-- *_rate / avg_* columns are the monthly values for convenience.
-- Grain: scenario_id, month_start.

with scenarios as (

    select scenario_id from {{ ref('dim_scenario') }}

),

months as (

    select distinct month_start from {{ ref('dim_date') }}

),

spine as (

    select scenarios.scenario_id, months.month_start
    from scenarios
    cross join months

),

-- Customer service, by the month the line was promised for.
service as (

    select
        scenario_id,
        date_trunc('month', promise_date)::date                 as month_start,
        count_if(is_service_measured)                           as service_lines,
        count_if(is_otif)                                       as otif_lines,
        count_if(is_service_measured and is_delivered_on_time)  as on_time_lines,
        count_if(is_service_measured and is_in_full)            as in_full_lines,
        sum(iff(is_service_measured and delivery_delay_days > 0, delivery_delay_days, 0)) as late_delay_days,
        count_if(is_service_measured and delivery_delay_days > 0) as late_lines
    from {{ ref('fct_sales_order_lines') }}
    group by 1, 2

),

-- Demand and lost sales, by order month.
demand as (

    select
        scenario_id,
        date_trunc('month', order_date)::date                   as month_start,
        count(*)                                                as order_lines,
        sum(ordered_qty)                                        as ordered_qty,
        sum(order_value_eur)                                    as order_value_eur,
        count_if(is_rejected)                                   as rejected_lines,
        sum(lost_qty + cancelled_qty)                           as lost_or_cancelled_qty,
        sum(promised_lead_days)                                 as promised_lead_days_sum
    from {{ ref('fct_sales_order_lines') }}
    group by 1, 2

),

billing as (

    select
        scenario_id,
        date_trunc('month', billing_date)::date                 as month_start,
        sum(revenue_eur)                                        as revenue_eur,
        sum(cost_of_sales_eur)                                  as cost_of_sales_eur,
        sum(gross_margin_eur)                                   as gross_margin_eur
    from {{ ref('fct_billing_items') }}
    group by 1, 2

),

costs as (

    select
        scenario_id,
        date_trunc('month', posting_date)::date                 as month_start,
        sum(iff(cost_type = 'PENALTY', amount_eur, 0))                  as penalty_cost_eur,
        sum(iff(cost_type = 'RUSH_FREIGHT', amount_eur, 0))             as rush_freight_cost_eur,
        sum(iff(cost_type = 'EXPEDITE_FREIGHT', amount_eur, 0))         as expedite_freight_cost_eur,
        sum(iff(cost_type = 'RUSH_PREMIUM', amount_eur, 0))             as rush_premium_cost_eur,
        sum(iff(cost_type in ('SCRAP', 'RETURN_SCRAP'), amount_eur, 0)) as scrap_cost_eur,
        sum(iff(cost_type = 'HOLDING', amount_eur, 0))                  as holding_cost_eur,
        sum(iff(cost_type = 'EXTRA_SHIFT', amount_eur, 0))              as extra_shift_cost_eur,
        sum(iff(cost_group = 'Variances', amount_eur, 0))               as variance_cost_eur,
        sum(amount_eur)                                                 as total_operational_cost_eur
    from {{ ref('fct_cost_postings') }}
    group by 1, 2

),

collections as (

    select
        scenario_id,
        date_trunc('month', payment_date)::date                 as month_start,
        count(*)                                                as payments,
        sum(amount_eur)                                         as collected_eur,
        sum(days_to_pay)                                        as days_to_pay_sum,
        count_if(is_paid_late)                                  as late_payments,
        count_if(is_disputed)                                   as disputed_payments
    from {{ ref('fct_customer_payments') }}
    group by 1, 2

),

inventory as (

    select
        scenario_id,
        date_trunc('month', snapshot_date)::date                as month_start,
        count(distinct snapshot_date)                           as inventory_days,
        sum(stock_value_eur)                                    as stock_value_eur_day_sum,
        count_if(is_stockout and material_type = 'FERT')        as fg_stockout_sku_days,
        count_if(material_type = 'FERT')                        as fg_sku_days
    from {{ ref('fct_inventory_daily') }}
    group by 1, 2

),

-- Supplier performance, by the month the delivery was confirmed for.
supply as (

    select
        scenario_id,
        date_trunc('month', confirmed_delivery_date)::date      as month_start,
        count_if(is_received)                                   as received_po_lines,
        count_if(is_received_on_time)                           as on_time_po_lines,
        sum(iff(is_received, actual_lead_days, 0))              as actual_lead_days_sum,
        count_if(is_expedited)                                  as expedited_po_lines
    from {{ ref('fct_purchase_order_lines') }}
    group by 1, 2

),

production as (

    select
        scenario_id,
        date_trunc('month', finish_date)::date                  as month_start,
        count_if(is_finished)                                   as finished_prod_orders,
        sum(iff(is_finished, throughput_days, 0))               as throughput_days_sum,
        sum(iff(is_finished, component_wait_days, 0))           as component_wait_days_sum,
        sum(delivered_qty)                                      as produced_qty,
        sum(scrap_qty)                                          as production_scrap_qty
    from {{ ref('fct_production_orders') }}
    group by 1, 2

),

capacity as (

    select
        scenario_id,
        date_trunc('month', calendar_date)::date                as month_start,
        sum(available_minutes)                                  as available_minutes,
        sum(load_minutes)                                       as load_minutes,
        sum(downtime_minutes)                                   as downtime_minutes
    from {{ ref('fct_work_center_daily') }}
    group by 1, 2

),

-- Forecast accuracy of finished goods (customer demand), by the month of the forecast week.
forecast as (

    select
        scenario_id,
        date_trunc('month', week_start)::date                   as month_start,
        sum(forecast_qty)                                       as forecast_qty,
        sum(ordered_qty)                                        as forecast_ordered_qty,
        sum(forecast_abs_error_qty)                             as forecast_abs_error_qty
    from {{ ref('fct_demand_forecast_weekly') }}
    where is_independent_demand
    group by 1, 2

),

-- Payments to suppliers, by payment month.
payables as (

    select
        scenario_id,
        date_trunc('month', payment_date)::date                 as month_start,
        count(*)                                                as supplier_payments,
        sum(amount_eur)                                         as paid_to_suppliers_eur,
        sum(days_to_pay)                                        as supplier_days_to_pay_sum
    from {{ ref('fct_vendor_payments') }}
    group by 1, 2

),

-- Customer returns, by return month.
returns as (

    select
        scenario_id,
        date_trunc('month', return_date)::date                  as month_start,
        count(*)                                                as return_lines,
        sum(returned_qty)                                       as returned_qty,
        sum(credit_amount_eur)                                  as return_credit_eur
    from {{ ref('fct_returns') }}
    group by 1, 2

),

joined as (

    select
        spine.scenario_id,
        spine.month_start,
        coalesce(service.service_lines, 0)              as service_lines,
        coalesce(service.otif_lines, 0)                 as otif_lines,
        coalesce(service.on_time_lines, 0)              as on_time_lines,
        coalesce(service.in_full_lines, 0)              as in_full_lines,
        coalesce(service.late_lines, 0)                 as late_lines,
        coalesce(service.late_delay_days, 0)            as late_delay_days,
        coalesce(demand.order_lines, 0)                 as order_lines,
        coalesce(demand.ordered_qty, 0)                 as ordered_qty,
        coalesce(demand.order_value_eur, 0)             as order_value_eur,
        coalesce(demand.rejected_lines, 0)              as rejected_lines,
        coalesce(demand.lost_or_cancelled_qty, 0)       as lost_or_cancelled_qty,
        coalesce(demand.promised_lead_days_sum, 0)      as promised_lead_days_sum,
        coalesce(billing.revenue_eur, 0)                as revenue_eur,
        coalesce(billing.cost_of_sales_eur, 0)          as cost_of_sales_eur,
        coalesce(billing.gross_margin_eur, 0)           as gross_margin_eur,
        coalesce(costs.penalty_cost_eur, 0)             as penalty_cost_eur,
        coalesce(costs.rush_freight_cost_eur, 0)        as rush_freight_cost_eur,
        coalesce(costs.expedite_freight_cost_eur, 0)    as expedite_freight_cost_eur,
        coalesce(costs.rush_premium_cost_eur, 0)        as rush_premium_cost_eur,
        coalesce(costs.scrap_cost_eur, 0)               as scrap_cost_eur,
        coalesce(costs.holding_cost_eur, 0)             as holding_cost_eur,
        coalesce(costs.extra_shift_cost_eur, 0)         as extra_shift_cost_eur,
        coalesce(costs.variance_cost_eur, 0)            as variance_cost_eur,
        coalesce(costs.total_operational_cost_eur, 0)   as total_operational_cost_eur,
        coalesce(collections.payments, 0)               as payments,
        coalesce(collections.collected_eur, 0)          as collected_eur,
        coalesce(collections.days_to_pay_sum, 0)        as days_to_pay_sum,
        coalesce(collections.late_payments, 0)          as late_payments,
        coalesce(collections.disputed_payments, 0)      as disputed_payments,
        coalesce(inventory.inventory_days, 0)           as inventory_days,
        coalesce(inventory.stock_value_eur_day_sum, 0)  as stock_value_eur_day_sum,
        coalesce(inventory.fg_stockout_sku_days, 0)     as fg_stockout_sku_days,
        coalesce(inventory.fg_sku_days, 0)              as fg_sku_days,
        coalesce(supply.received_po_lines, 0)           as received_po_lines,
        coalesce(supply.on_time_po_lines, 0)            as on_time_po_lines,
        coalesce(supply.actual_lead_days_sum, 0)        as actual_lead_days_sum,
        coalesce(supply.expedited_po_lines, 0)          as expedited_po_lines,
        coalesce(production.finished_prod_orders, 0)    as finished_prod_orders,
        coalesce(production.throughput_days_sum, 0)     as throughput_days_sum,
        coalesce(production.component_wait_days_sum, 0) as component_wait_days_sum,
        coalesce(production.produced_qty, 0)            as produced_qty,
        coalesce(production.production_scrap_qty, 0)    as production_scrap_qty,
        coalesce(capacity.available_minutes, 0)         as available_minutes,
        coalesce(capacity.load_minutes, 0)              as load_minutes,
        coalesce(capacity.downtime_minutes, 0)          as downtime_minutes,
        coalesce(forecast.forecast_qty, 0)              as forecast_qty,
        coalesce(forecast.forecast_ordered_qty, 0)      as forecast_ordered_qty,
        coalesce(forecast.forecast_abs_error_qty, 0)    as forecast_abs_error_qty,
        coalesce(payables.supplier_payments, 0)         as supplier_payments,
        coalesce(payables.paid_to_suppliers_eur, 0)     as paid_to_suppliers_eur,
        coalesce(payables.supplier_days_to_pay_sum, 0)  as supplier_days_to_pay_sum,
        coalesce(returns.return_lines, 0)               as return_lines,
        coalesce(returns.returned_qty, 0)               as returned_qty,
        coalesce(returns.return_credit_eur, 0)          as return_credit_eur
    from spine
    left join service     on service.scenario_id = spine.scenario_id     and service.month_start = spine.month_start
    left join demand      on demand.scenario_id = spine.scenario_id      and demand.month_start = spine.month_start
    left join billing     on billing.scenario_id = spine.scenario_id     and billing.month_start = spine.month_start
    left join costs       on costs.scenario_id = spine.scenario_id       and costs.month_start = spine.month_start
    left join collections on collections.scenario_id = spine.scenario_id and collections.month_start = spine.month_start
    left join inventory   on inventory.scenario_id = spine.scenario_id   and inventory.month_start = spine.month_start
    left join supply      on supply.scenario_id = spine.scenario_id      and supply.month_start = spine.month_start
    left join production  on production.scenario_id = spine.scenario_id and production.month_start = spine.month_start
    left join capacity    on capacity.scenario_id = spine.scenario_id    and capacity.month_start = spine.month_start
    left join forecast    on forecast.scenario_id = spine.scenario_id    and forecast.month_start = spine.month_start
    left join payables    on payables.scenario_id = spine.scenario_id    and payables.month_start = spine.month_start
    left join returns     on returns.scenario_id = spine.scenario_id     and returns.month_start = spine.month_start

)

select
    *,
    {{ safe_ratio('otif_lines', 'service_lines') }}                       as otif_rate,
    {{ safe_ratio('on_time_lines', 'service_lines') }}                    as on_time_rate,
    {{ safe_ratio('in_full_lines', 'service_lines') }}                    as in_full_rate,
    {{ safe_ratio('late_delay_days', 'late_lines', 2) }}                  as avg_delay_days_when_late,
    {{ safe_ratio('gross_margin_eur', 'revenue_eur') }}                   as gross_margin_rate,
    {{ safe_ratio('stock_value_eur_day_sum', 'inventory_days', 2) }}      as avg_stock_value_eur,
    {{ safe_ratio('fg_stockout_sku_days', 'fg_sku_days') }}               as fg_stockout_rate,
    {{ safe_ratio('days_to_pay_sum', 'payments', 2) }}                    as avg_days_to_pay,
    {{ safe_ratio('late_payments', 'payments') }}                         as late_payment_rate,
    {{ safe_ratio('on_time_po_lines', 'received_po_lines') }}             as supplier_on_time_rate,
    {{ safe_ratio('actual_lead_days_sum', 'received_po_lines', 2) }}      as avg_supplier_lead_days,
    {{ safe_ratio('throughput_days_sum', 'finished_prod_orders', 2) }}    as avg_throughput_days,
    {{ safe_ratio('component_wait_days_sum', 'finished_prod_orders', 2) }} as avg_component_wait_days,
    {{ safe_ratio('load_minutes', 'available_minutes') }}                 as capacity_utilization,
    -- Forecast accuracy = 1 - weighted absolute percentage error (WAPE).
    1 - {{ safe_ratio('forecast_abs_error_qty', 'forecast_ordered_qty') }} as forecast_accuracy,
    {{ safe_ratio('supplier_days_to_pay_sum', 'supplier_payments', 2) }}  as avg_supplier_days_to_pay
from joined
