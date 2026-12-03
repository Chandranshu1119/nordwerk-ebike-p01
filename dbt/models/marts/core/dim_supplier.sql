-- Supplier dimension.
select
    supplier_id,
    supplier_name,
    supplied_category,
    country,
    currency,
    payment_terms_days,
    master_planned_delivery_days
from {{ ref('int_suppliers') }}
