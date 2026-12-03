-- Sales order line with its schedule lines and deliveries rolled up, and the
-- customer-facing service measures: on time, in full, OTIF.
-- Grain: scenario_id, sales_order, item.

with orders as (

    {{ scenario_rows('stg_vbak') }}

),

lines as (

    {{ scenario_rows('stg_vbap') }}

),

schedule_lines as (

    select
        scenario_id,
        sales_order,
        item,
        count(*)                                  as n_schedule_lines,
        sum(confirmed_qty)                        as confirmed_qty,
        sum(coalesce(cancel_qty, 0))              as cancelled_qty,
        max(confirmed_date)                       as last_confirmed_date,
        boolor_agg(atp_basis = 'REPLENISH')       as needs_replenishment
    from ({{ scenario_rows('stg_vbep') }})
    group by 1, 2, 3

),

deliveries as (

    select
        scenario_id,
        sales_order,
        so_item                                   as item,
        count(distinct delivery)                  as n_deliveries,
        sum(qty)                                  as delivered_qty,
        min(goods_issue_date)                     as first_goods_issue_date,
        min(delivered_date)                       as first_delivered_date,
        max(delivered_date)                       as last_delivered_date
    from ({{ scenario_rows('stg_lips') }})
    group by 1, 2, 3

),

scenarios as (

    select scenario_id, data_end_date from {{ ref('int_scenarios') }}

),

joined as (

    select
        lines.scenario_id,
        lines.sales_order,
        lines.item,
        orders.order_date,
        orders.customer_id,
        orders.order_type,
        orders.rush_flag = 1                                  as is_rush_order,
        orders.promo_flag = 1                                 as is_promo_order,
        lines.sku_id,
        lines.qty                                             as ordered_qty,
        lines.net_price_eur,
        lines.qty * lines.net_price_eur                       as order_value_eur,
        lines.requested_date,
        lines.offered_promise_date                            as promise_date,
        datediff('day', orders.order_date, lines.requested_date)       as requested_lead_days,
        datediff('day', orders.order_date, lines.offered_promise_date) as promised_lead_days,
        lines.rejection_reason,
        lines.rejection_reason is not null                    as is_rejected,
        coalesce(lines.lost_qty, 0)                           as lost_qty,
        coalesce(schedule_lines.n_schedule_lines, 0)          as n_schedule_lines,
        coalesce(schedule_lines.confirmed_qty, 0)             as confirmed_qty,
        coalesce(schedule_lines.cancelled_qty, 0)             as cancelled_qty,
        coalesce(schedule_lines.needs_replenishment, false)   as needs_replenishment,
        coalesce(deliveries.n_deliveries, 0)                  as n_deliveries,
        coalesce(deliveries.delivered_qty, 0)                 as delivered_qty,
        deliveries.first_goods_issue_date,
        deliveries.first_delivered_date,
        deliveries.last_delivered_date,
        scenarios.data_end_date
    from lines
    inner join orders
        on  orders.scenario_id = lines.scenario_id
        and orders.sales_order = lines.sales_order
    inner join scenarios
        on scenarios.scenario_id = lines.scenario_id
    left join schedule_lines
        on  schedule_lines.scenario_id = lines.scenario_id
        and schedule_lines.sales_order = lines.sales_order
        and schedule_lines.item = lines.item
    left join deliveries
        on  deliveries.scenario_id = lines.scenario_id
        and deliveries.sales_order = lines.sales_order
        and deliveries.item = lines.item

)

select
    *,
    ordered_qty - delivered_qty                                as undelivered_qty,
    delivered_qty >= ordered_qty                               as is_in_full,
    last_delivered_date <= promise_date                        as is_delivered_on_time,
    last_delivered_date <= requested_date                      as is_delivered_by_request,
    datediff('day', promise_date, last_delivered_date)         as delivery_delay_days,
    -- Service is measured on accepted lines that were due inside the data window.
    not is_rejected and promise_date <= data_end_date          as is_service_measured,
    case
        when not is_rejected and promise_date <= data_end_date
            then coalesce(delivered_qty >= ordered_qty and last_delivered_date <= promise_date, false)
    end                                                        as is_otif
from joined
