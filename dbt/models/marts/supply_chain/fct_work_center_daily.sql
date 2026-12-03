-- Work center capacity and load per working day. Grain: scenario_id, work_center_id, calendar_date.
select
    scenario_id,
    work_center_id,
    calendar_date,
    date_trunc('month', calendar_date)::date   as month_start,
    capacity_factor,
    capacity_minutes,
    downtime_minutes,
    unplanned_downtime_minutes,
    available_minutes,
    load_minutes,
    {{ safe_ratio('load_minutes', 'available_minutes') }} as utilization,
    yield_qty,
    scrap_qty
from {{ ref('int_work_center_daily') }}
