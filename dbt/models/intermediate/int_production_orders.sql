-- Production order with its operation confirmations rolled up.
-- Grain: scenario_id, prod_order.

with orders as (

    {{ scenario_rows('stg_afko') }}

),

confirmations as (

    select
        scenario_id,
        prod_order,
        count(*)                      as n_confirmations,
        count(distinct work_center_id) as n_work_centers,
        sum(minutes)                  as confirmed_minutes,
        sum(yield_qty)                as confirmed_yield_qty,
        sum(scrap_qty)                as confirmed_scrap_qty,
        min(confirm_date)             as first_confirm_date,
        max(confirm_date)             as last_confirm_date
    from ({{ scenario_rows('stg_afru') }})
    group by 1, 2

)

select
    orders.scenario_id,
    orders.prod_order,
    orders.sku_id,
    orders.status,
    orders.status = 'DONE'                                         as is_finished,
    orders.created_date,
    orders.release_date,
    orders.finish_date,
    orders.qty_planned                                             as planned_qty,
    orders.qty_delivered                                           as delivered_qty,
    orders.qty_scrap                                               as scrap_qty,
    orders.planned_lt_days                                         as planned_lead_days,
    orders.wait_days_components                                    as component_wait_days,
    orders.blocking_skus,
    orders.priority_flag = 1                                       as is_priority,
    orders.rush_sales_order is not null                            as is_rush,
    orders.rush_sales_order,
    -- Created -> released is mostly waiting for components; released -> finished is shop-floor time.
    datediff('day', orders.created_date, orders.release_date)      as release_wait_days,
    datediff('day', orders.release_date, orders.finish_date)       as throughput_days,
    datediff('day', orders.created_date, orders.finish_date)       as order_lead_days,
    coalesce(confirmations.n_confirmations, 0)                     as n_confirmations,
    coalesce(confirmations.n_work_centers, 0)                      as n_work_centers,
    coalesce(confirmations.confirmed_minutes, 0)                   as confirmed_minutes,
    coalesce(confirmations.confirmed_yield_qty, 0)                 as confirmed_yield_qty,
    coalesce(confirmations.confirmed_scrap_qty, 0)                 as confirmed_scrap_qty,
    confirmations.first_confirm_date,
    confirmations.last_confirm_date
from orders
left join confirmations
    on  confirmations.scenario_id = orders.scenario_id
    and confirmations.prod_order = orders.prod_order
