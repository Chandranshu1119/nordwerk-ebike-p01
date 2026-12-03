-- Customer (dealer) dimension.
select
    customer_id,
    customer_name,
    city,
    region,
    country,
    size_class,
    customer_since,
    payment_terms_days,
    discount_pct,
    requires_complete_delivery,
    carrier_days_base,
    requested_lead_days_mean,
    is_possible_duplicate
from {{ ref('int_customers') }}
