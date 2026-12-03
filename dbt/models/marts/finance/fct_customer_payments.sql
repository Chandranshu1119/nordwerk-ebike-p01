-- Customer payments against invoices. Grain: scenario_id, payment_doc.
select
    scenario_id,
    payment_doc,
    billing_doc,
    customer_id,
    billing_date,
    due_date,
    payment_terms_days,
    payment_date,
    date_trunc('month', payment_date)::date    as payment_month,
    amount_eur,
    days_to_pay,
    days_beyond_terms,
    is_paid_late,
    is_disputed,
    is_missing_amount
from {{ ref('int_customer_payments') }}
