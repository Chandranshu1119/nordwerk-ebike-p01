-- Weekly demand forecast against orders received. Grain: scenario_id, sku_id, week_start.
select
    scenario_id,
    sku_id,
    week_start,
    date_trunc('month', week_start)::date      as week_month,
    is_independent_demand,
    forecast_run_id,
    forecast_method,
    rate_per_workday,
    workdays_in_week,
    forecast_qty,
    ordered_qty,
    forecast_error_qty,
    forecast_abs_error_qty
from {{ ref('int_demand_forecast_weekly') }}
