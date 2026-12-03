-- Weekly demand forecast per material against the orders actually received.
-- Grain: scenario_id, sku_id, week_start. Each forecast run covers one week.
-- forecast_qty = forecast rate per working day x working days in the week.
-- The forecast covers every material, components included (dependent demand from
-- the BOM). Only finished goods (FERT) are ordered by customers, so forecast
-- accuracy is measured on is_independent_demand rows.

with forecasts as (

    {{ scenario_rows('stg_mpop_forecast') }}

),

materials as (

    select sku_id, material_type from ({{ master_rows('stg_mara') }})

),

calendar as (

    select calendar_date, is_workday from {{ ref('int_calendar') }}

),

weeks as (

    select
        forecasts.scenario_id,
        forecasts.sku_id,
        forecasts.week_start,
        forecasts.forecast_run_id,
        forecasts.method                       as forecast_method,
        forecasts.rate_per_workday,
        count_if(calendar.is_workday)          as workdays_in_week
    from forecasts
    left join calendar
        on calendar.calendar_date between forecasts.week_start and dateadd('day', 6, forecasts.week_start)
    group by 1, 2, 3, 4, 5, 6

),

orders as (

    select
        weeks.scenario_id,
        weeks.sku_id,
        weeks.week_start,
        sum(lines.ordered_qty)                 as ordered_qty
    from weeks
    inner join {{ ref('int_sales_order_lines') }} as lines
        on  lines.scenario_id = weeks.scenario_id
        and lines.sku_id = weeks.sku_id
        and lines.order_date between weeks.week_start and dateadd('day', 6, weeks.week_start)
    group by 1, 2, 3

)

select
    weeks.scenario_id,
    weeks.sku_id,
    weeks.week_start,
    materials.material_type = 'FERT'                                         as is_independent_demand,
    weeks.forecast_run_id,
    weeks.forecast_method,
    weeks.rate_per_workday,
    weeks.workdays_in_week,
    weeks.rate_per_workday * weeks.workdays_in_week                          as forecast_qty,
    coalesce(orders.ordered_qty, 0)                                          as ordered_qty,
    weeks.rate_per_workday * weeks.workdays_in_week - coalesce(orders.ordered_qty, 0) as forecast_error_qty,
    abs(weeks.rate_per_workday * weeks.workdays_in_week - coalesce(orders.ordered_qty, 0)) as forecast_abs_error_qty
from weeks
left join materials
    on materials.sku_id = weeks.sku_id
left join orders
    on  orders.scenario_id = weeks.scenario_id
    and orders.sku_id = weeks.sku_id
    and orders.week_start = weeks.week_start
