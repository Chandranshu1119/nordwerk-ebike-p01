with work_centers as (

    {{ master_rows('stg_crhd') }}

),

machines as (

    select work_center_id, count(*) as n_registered_machines
    from ({{ master_rows('stg_equi') }})
    group by 1

)

select
    work_centers.work_center_id,
    work_centers.name                                          as work_center_name,
    work_centers.n_machines,
    coalesce(machines.n_registered_machines, 0)                as n_registered_machines,
    work_centers.minutes_per_machine_day,
    work_centers.n_machines * work_centers.minutes_per_machine_day as base_capacity_minutes_per_day
from work_centers
left join machines
    on machines.work_center_id = work_centers.work_center_id
