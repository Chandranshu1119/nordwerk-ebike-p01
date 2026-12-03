-- Supplier payments (accounts payable). Grain: scenario_id, payment_doc.
select
    scenario_id,
    payment_doc,
    invoice_doc,
    po_id,
    supplier_id,
    invoice_date,
    due_date,
    payment_date,
    date_trunc('month', payment_date)::date    as payment_month,
    currency,
    amount_doc_ccy,
    exchange_rate,
    amount_eur,
    days_to_pay,
    days_beyond_terms,
    is_paid_late
from {{ ref('int_vendor_payments') }}
