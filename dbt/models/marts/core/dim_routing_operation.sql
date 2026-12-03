-- Routing operations per material. Grain: sku_id, operation_no.
select
    sku_id,
    operation_no,
    work_center_id,
    minutes_per_unit
from {{ ref('int_routing_operations') }}
