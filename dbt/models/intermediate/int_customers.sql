select
    customer_id,
    name                         as customer_name,
    city,
    region,
    country,
    size_class,
    customer_since,
    payment_terms_days,
    discount_pct,
    complete_delivery_flag = 1   as requires_complete_delivery,
    carrier_days_base,
    requested_lead_days_mean,
    _dq_duplicate_entity         as is_possible_duplicate
from ({{ master_rows('stg_kna1') }})
