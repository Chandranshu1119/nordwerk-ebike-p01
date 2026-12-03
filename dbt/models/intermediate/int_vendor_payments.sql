-- Payments to suppliers against their invoices (accounts payable).
-- Grain: scenario_id, payment_doc.

with payments as (

    {{ scenario_rows('stg_vendor_payment') }}

),

invoices as (

    {{ scenario_rows('stg_rbkp') }}

)

select
    payments.scenario_id,
    payments.payment_doc,
    payments.invoice_doc,
    invoices.po_id,
    payments.supplier_id,
    invoices.invoice_date,
    invoices.due_date,
    payments.payment_date,
    payments.currency,
    payments.amount_doc_ccy,
    payments.exchange_rate,
    payments.amount_eur,
    datediff('day', invoices.invoice_date, payments.payment_date)  as days_to_pay,
    datediff('day', invoices.due_date, payments.payment_date)      as days_beyond_terms,
    payments.payment_date > invoices.due_date                      as is_paid_late
from payments
left join invoices
    on  invoices.scenario_id = payments.scenario_id
    and invoices.invoice_doc = payments.invoice_doc
