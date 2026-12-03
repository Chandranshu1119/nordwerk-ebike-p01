-- Capacity, downtime and confirmed load per work center and working day.
-- Grain: scenario_id, work_center_id, calendar_date (working days only).
-- Capacity = machines x minutes per machine-day x capacity factor; the factor
-- comes from PLAN_PARAMS (scope WC) and changes by scenario (e.g. B_CAP).

with scenarios as (

    select scenario_id from {{ ref('int_scenarios') }}

),

work_centers as (

    {{ master_rows('stg_crhd') }}

),

working_days as (

    select date as calendar_date
    from {{ ref('stg_dim_date') }}
    where is_workday = 1

),

capacity_factors as (

    select
        scenario_id,
        scope_id                                        as work_center_id,
        try_to_number(value, 10, 4)                     as capacity_factor,
        valid_from,
        coalesce(try_to_date(valid_to), '9999-12-31'::date) as valid_to
    from ({{ scenario_rows('stg_plan_params') }})
    where scope = 'WC'
      and param_name = 'capacity_factor'

),

spine as (

    select
        scenarios.scenario_id,
        work_centers.work_center_id,
        work_centers.n_machines,
        work_centers.minutes_per_machine_day,
        working_days.calendar_date
    from scenarios
    cross join work_centers
    cross join working_days

),

downtime as (

    select
        scenario_id,
        work_center_id,
        event_date                                     as calendar_date,
        sum(minutes)                                   as downtime_minutes,
        sum(iff(event_type = 'UNPLANNED', minutes, 0)) as unplanned_downtime_minutes
    from ({{ scenario_rows('stg_machine_downtime') }})
    group by 1, 2, 3

),

load as (

    select
        scenario_id,
        work_center_id,
        confirm_date                                   as calendar_date,
        sum(minutes)                                   as load_minutes,
        sum(yield_qty)                                 as yield_qty,
        sum(scrap_qty)                                 as scrap_qty
    from ({{ scenario_rows('stg_afru') }})
    group by 1, 2, 3

)

select
    spine.scenario_id,
    spine.work_center_id,
    spine.calendar_date,
    spine.n_machines,
    coalesce(capacity_factors.capacity_factor, 1)                                     as capacity_factor,
    spine.n_machines * spine.minutes_per_machine_day
        * coalesce(capacity_factors.capacity_factor, 1)                               as capacity_minutes,
    coalesce(downtime.downtime_minutes, 0)                                            as downtime_minutes,
    coalesce(downtime.unplanned_downtime_minutes, 0)                                  as unplanned_downtime_minutes,
    spine.n_machines * spine.minutes_per_machine_day
        * coalesce(capacity_factors.capacity_factor, 1)
        - coalesce(downtime.downtime_minutes, 0)                                      as available_minutes,
    coalesce(load.load_minutes, 0)                                                    as load_minutes,
    coalesce(load.yield_qty, 0)                                                       as yield_qty,
    coalesce(load.scrap_qty, 0)                                                       as scrap_qty
from spine
left join capacity_factors
    on  capacity_factors.scenario_id = spine.scenario_id
    and capacity_factors.work_center_id = spine.work_center_id
    and spine.calendar_date between capacity_factors.valid_from and capacity_factors.valid_to
left join downtime
    on  downtime.scenario_id = spine.scenario_id
    and downtime.work_center_id = spine.work_center_id
    and downtime.calendar_date = spine.calendar_date
left join load
    on  load.scenario_id = spine.scenario_id
    and load.work_center_id = spine.work_center_id
    and load.calendar_date = spine.calendar_date
