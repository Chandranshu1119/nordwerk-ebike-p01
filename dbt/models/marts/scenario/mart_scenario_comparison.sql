-- One row per scenario over the comparison window: every full month after the
-- fork date (2025-11 to 2026-10), with the change against BASE.
-- Rates are recomputed from the summed numerators and denominators.
-- Grain: scenario_id.

with scenarios as (

    select * from {{ ref('dim_scenario') }}

),

window_months as (

    select monthly.*
    from {{ ref('mart_scenario_kpis_monthly') }} as monthly
    inner join scenarios
        on scenarios.scenario_id = monthly.scenario_id
    where monthly.month_start > scenarios.comparison_start_date
      and monthly.month_start <= date_trunc('month', scenarios.data_end_date)
      -- only complete months: the last data day must close the month
      and last_day(monthly.month_start) <= scenarios.data_end_date

),

totals as (

    select
        scenario_id,
        min(month_start) as window_start_month,
        max(month_start) as window_end_month,
        count(*)         as window_months,
        sum(service_lines) as service_lines,
        sum(otif_lines) as otif_lines,
        sum(on_time_lines) as on_time_lines,
        sum(in_full_lines) as in_full_lines,
        sum(late_lines) as late_lines,
        sum(late_delay_days) as late_delay_days,
        sum(order_lines) as order_lines,
        sum(ordered_qty) as ordered_qty,
        sum(order_value_eur) as order_value_eur,
        sum(rejected_lines) as rejected_lines,
        sum(lost_or_cancelled_qty) as lost_or_cancelled_qty,
        sum(revenue_eur) as revenue_eur,
        sum(cost_of_sales_eur) as cost_of_sales_eur,
        sum(gross_margin_eur) as gross_margin_eur,
        sum(penalty_cost_eur) as penalty_cost_eur,
        sum(rush_freight_cost_eur) as rush_freight_cost_eur,
        sum(expedite_freight_cost_eur) as expedite_freight_cost_eur,
        sum(rush_premium_cost_eur) as rush_premium_cost_eur,
        sum(scrap_cost_eur) as scrap_cost_eur,
        sum(holding_cost_eur) as holding_cost_eur,
        sum(extra_shift_cost_eur) as extra_shift_cost_eur,
        sum(variance_cost_eur) as variance_cost_eur,
        sum(total_operational_cost_eur) as total_operational_cost_eur,
        sum(payments) as payments,
        sum(collected_eur) as collected_eur,
        sum(days_to_pay_sum) as days_to_pay_sum,
        sum(late_payments) as late_payments,
        sum(inventory_days) as inventory_days,
        sum(stock_value_eur_day_sum) as stock_value_eur_day_sum,
        sum(fg_stockout_sku_days) as fg_stockout_sku_days,
        sum(fg_sku_days) as fg_sku_days,
        sum(received_po_lines) as received_po_lines,
        sum(on_time_po_lines) as on_time_po_lines,
        sum(actual_lead_days_sum) as actual_lead_days_sum,
        sum(expedited_po_lines) as expedited_po_lines,
        sum(finished_prod_orders) as finished_prod_orders,
        sum(throughput_days_sum) as throughput_days_sum,
        sum(component_wait_days_sum) as component_wait_days_sum,
        sum(produced_qty) as produced_qty,
        sum(production_scrap_qty) as production_scrap_qty,
        sum(available_minutes) as available_minutes,
        sum(load_minutes) as load_minutes,
        sum(forecast_qty) as forecast_qty,
        sum(forecast_ordered_qty) as forecast_ordered_qty,
        sum(forecast_abs_error_qty) as forecast_abs_error_qty,
        sum(supplier_payments) as supplier_payments,
        sum(paid_to_suppliers_eur) as paid_to_suppliers_eur,
        sum(supplier_days_to_pay_sum) as supplier_days_to_pay_sum,
        sum(return_lines) as return_lines,
        sum(returned_qty) as returned_qty,
        sum(return_credit_eur) as return_credit_eur
    from window_months
    group by 1

),

kpis as (

    select
        totals.*,
        {{ safe_ratio('otif_lines', 'service_lines', 4) }} as otif_rate,
        {{ safe_ratio('on_time_lines', 'service_lines', 4) }} as on_time_rate,
        {{ safe_ratio('in_full_lines', 'service_lines', 4) }} as in_full_rate,
        {{ safe_ratio('late_delay_days', 'late_lines', 2) }} as avg_delay_days_when_late,
        {{ safe_ratio('gross_margin_eur', 'revenue_eur', 4) }} as gross_margin_rate,
        {{ safe_ratio('stock_value_eur_day_sum', 'inventory_days', 2) }} as avg_stock_value_eur,
        {{ safe_ratio('fg_stockout_sku_days', 'fg_sku_days', 4) }} as fg_stockout_rate,
        {{ safe_ratio('days_to_pay_sum', 'payments', 2) }} as avg_days_to_pay,
        {{ safe_ratio('late_payments', 'payments', 4) }} as late_payment_rate,
        {{ safe_ratio('on_time_po_lines', 'received_po_lines', 4) }} as supplier_on_time_rate,
        {{ safe_ratio('actual_lead_days_sum', 'received_po_lines', 2) }} as avg_supplier_lead_days,
        {{ safe_ratio('throughput_days_sum', 'finished_prod_orders', 2) }} as avg_throughput_days,
        {{ safe_ratio('component_wait_days_sum', 'finished_prod_orders', 2) }} as avg_component_wait_days,
        {{ safe_ratio('load_minutes', 'available_minutes', 4) }} as capacity_utilization,
        1 - {{ safe_ratio('forecast_abs_error_qty', 'forecast_ordered_qty', 4) }} as forecast_accuracy,
        {{ safe_ratio('supplier_days_to_pay_sum', 'supplier_payments', 2) }} as avg_supplier_days_to_pay,
        gross_margin_eur - total_operational_cost_eur as margin_after_operational_cost_eur
    from totals

),

baseline as (

    select * from kpis where scenario_id = '{{ var("baseline_scenario") }}'

)

select
    scenarios.scenario_id,
    scenarios.is_baseline,
    scenarios.change_id,
    scenarios.levers,
    scenarios.scenario_description,
    kpis.*  exclude (scenario_id),
    kpis.otif_rate - baseline.otif_rate as otif_rate_vs_base,
    kpis.on_time_rate - baseline.on_time_rate as on_time_rate_vs_base,
    kpis.in_full_rate - baseline.in_full_rate as in_full_rate_vs_base,
    kpis.avg_delay_days_when_late - baseline.avg_delay_days_when_late as avg_delay_days_when_late_vs_base,
    kpis.fg_stockout_rate - baseline.fg_stockout_rate as fg_stockout_rate_vs_base,
    kpis.avg_stock_value_eur - baseline.avg_stock_value_eur as avg_stock_value_eur_vs_base,
    kpis.supplier_on_time_rate - baseline.supplier_on_time_rate as supplier_on_time_rate_vs_base,
    kpis.avg_supplier_lead_days - baseline.avg_supplier_lead_days as avg_supplier_lead_days_vs_base,
    kpis.avg_throughput_days - baseline.avg_throughput_days as avg_throughput_days_vs_base,
    kpis.avg_component_wait_days - baseline.avg_component_wait_days as avg_component_wait_days_vs_base,
    kpis.capacity_utilization - baseline.capacity_utilization as capacity_utilization_vs_base,
    kpis.avg_days_to_pay - baseline.avg_days_to_pay as avg_days_to_pay_vs_base,
    kpis.late_payment_rate - baseline.late_payment_rate as late_payment_rate_vs_base,
    kpis.gross_margin_rate - baseline.gross_margin_rate as gross_margin_rate_vs_base,
    kpis.revenue_eur - baseline.revenue_eur as revenue_eur_vs_base,
    kpis.gross_margin_eur - baseline.gross_margin_eur as gross_margin_eur_vs_base,
    kpis.penalty_cost_eur - baseline.penalty_cost_eur as penalty_cost_eur_vs_base,
    kpis.rush_freight_cost_eur - baseline.rush_freight_cost_eur as rush_freight_cost_eur_vs_base,
    kpis.expedite_freight_cost_eur - baseline.expedite_freight_cost_eur as expedite_freight_cost_eur_vs_base,
    kpis.rush_premium_cost_eur - baseline.rush_premium_cost_eur as rush_premium_cost_eur_vs_base,
    kpis.scrap_cost_eur - baseline.scrap_cost_eur as scrap_cost_eur_vs_base,
    kpis.holding_cost_eur - baseline.holding_cost_eur as holding_cost_eur_vs_base,
    kpis.extra_shift_cost_eur - baseline.extra_shift_cost_eur as extra_shift_cost_eur_vs_base,
    kpis.total_operational_cost_eur - baseline.total_operational_cost_eur as total_operational_cost_eur_vs_base,
    kpis.margin_after_operational_cost_eur - baseline.margin_after_operational_cost_eur as margin_after_operational_cost_eur_vs_base,
    kpis.forecast_accuracy - baseline.forecast_accuracy as forecast_accuracy_vs_base,
    kpis.avg_supplier_days_to_pay - baseline.avg_supplier_days_to_pay as avg_supplier_days_to_pay_vs_base,
    kpis.returned_qty - baseline.returned_qty as returned_qty_vs_base
from kpis
inner join scenarios
    on scenarios.scenario_id = kpis.scenario_id
cross join baseline
