-- Purchase order line with header, info record, goods receipts, supplier
-- invoices and planner decisions, plus supplier delivery performance.
-- Grain: scenario_id, po_id, item.

with po_lines as (

    {{ scenario_rows('stg_ekpo') }}

),

po_headers as (

    {{ scenario_rows('stg_ekko') }}

),

info_records as (

    {{ master_rows('stg_eina') }}

),

invoices as (

    select
        scenario_id,
        po_id,
        po_item                                           as item,
        count(*)                                          as n_invoices,
        sum(amount_eur)                                   as invoiced_amount_eur,
        boolor_agg(status like 'BLOCKED%')                as has_blocked_invoice,
        min(invoice_date)                                 as first_invoice_date
    from ({{ scenario_rows('stg_rbkp') }})
    group by 1, 2, 3

),

decisions as (

    select
        scenario_id,
        po_id,
        po_item                                           as item,
        count(*)                                          as n_planner_decisions,
        count_if(decision = 'EXPEDITE')                   as n_expedite_decisions,
        count_if(decision = 'ACCEPT_DELAY')               as n_accept_delay_decisions,
        sum(coalesce(freight_cost_eur, 0))                as expedite_freight_eur
    from ({{ scenario_rows('stg_planner_decision') }})
    group by 1, 2, 3

),

joined as (

    select
        po_lines.scenario_id,
        po_lines.po_id,
        po_lines.item,
        po_headers.po_date,
        po_headers.supplier_id,
        po_lines.sku_id,
        po_lines.pr_id,
        po_lines.qty                                          as ordered_qty,
        po_lines.currency,
        po_lines.net_price_eur,
        po_lines.qty * po_lines.net_price_eur                 as line_value_eur,
        info_records.planned_delivery_days                    as master_planned_delivery_days,
        po_lines.confirmed_delivery_date,
        datediff('day', po_headers.po_date, po_lines.confirmed_delivery_date) as confirmed_lead_days,
        coalesce(po_lines.qty_received, 0)                    as received_qty,
        po_lines.first_receipt_date,
        po_lines.last_receipt_date,
        po_lines.expedited_flag = 1                           as is_expedited,
        coalesce(invoices.n_invoices, 0)                      as n_invoices,
        coalesce(invoices.invoiced_amount_eur, 0)             as invoiced_amount_eur,
        coalesce(invoices.has_blocked_invoice, false)         as has_blocked_invoice,
        coalesce(decisions.n_planner_decisions, 0)            as n_planner_decisions,
        coalesce(decisions.n_expedite_decisions, 0)           as n_expedite_decisions,
        coalesce(decisions.n_accept_delay_decisions, 0)       as n_accept_delay_decisions,
        coalesce(decisions.expedite_freight_eur, 0)           as expedite_freight_eur
    from po_lines
    inner join po_headers
        on  po_headers.scenario_id = po_lines.scenario_id
        and po_headers.po_id = po_lines.po_id
    -- The info record belongs to one supplier; lines ordered from another supplier get no master lead time.
    left join info_records
        on  info_records.sku_id = po_lines.sku_id
        and info_records.supplier_id = po_headers.supplier_id
    left join invoices
        on  invoices.scenario_id = po_lines.scenario_id
        and invoices.po_id = po_lines.po_id
        and invoices.item = po_lines.item
    left join decisions
        on  decisions.scenario_id = po_lines.scenario_id
        and decisions.po_id = po_lines.po_id
        and decisions.item = po_lines.item

)

select
    *,
    first_receipt_date is not null                                    as is_received,
    datediff('day', po_date, first_receipt_date)                      as actual_lead_days,
    datediff('day', confirmed_delivery_date, first_receipt_date)      as receipt_delay_days,
    first_receipt_date <= confirmed_delivery_date                     as is_received_on_time,
    received_qty >= ordered_qty                                       as is_received_in_full
from joined
