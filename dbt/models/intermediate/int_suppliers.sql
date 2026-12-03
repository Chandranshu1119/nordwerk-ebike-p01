select
    supplier_id,
    name                            as supplier_name,
    role                            as supplied_category,
    country,
    currency,
    payment_terms_days,
    master_planned_delivery_days
from ({{ master_rows('stg_lfa1') }})
