-- Work center dimension.
select
    work_center_id,
    work_center_name,
    n_machines,
    n_registered_machines,
    minutes_per_machine_day,
    base_capacity_minutes_per_day
from {{ ref('int_work_centers') }}
