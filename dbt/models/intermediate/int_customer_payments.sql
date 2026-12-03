-- Incoming payment against its invoice.
-- Grain: scenario_id, payment_doc.

with payments as (

    {{ scenario_rows('stg_customer_payment') }}

),

invoices as (

    {{ scenario_rows('stg_vbrk') }}

)

select
    payments.scenario_id,
    payments.payment_doc,
    payments.billing_doc,
    payments.customer_id,
    invoices.billing_date,
    invoices.due_date,
    invoices.payment_terms_days,
    payments.payment_date,
    payments.amount_eur,
    payments.disputed_flag = 1                                   as is_disputed,
    datediff('day', invoices.billing_date, payments.payment_date) as days_to_pay,
    datediff('day', invoices.due_date, payments.payment_date)     as days_beyond_terms,
    payments.payment_date > invoices.due_date                    as is_paid_late,
    payments._dq_missing_amount                                  as is_missing_amount
from payments
left join invoices
    on  invoices.scenario_id = payments.scenario_id
    and invoices.billing_doc = payments.billing_doc
