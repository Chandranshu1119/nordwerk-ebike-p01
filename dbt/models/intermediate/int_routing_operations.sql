-- Routing: operations per material and the work center that performs them.
-- Grain: sku_id, op_no.

select
    sku_id,
    op_no                    as operation_no,
    work_center_id,
    minutes_per_unit
from ({{ master_rows('stg_plpo') }})
