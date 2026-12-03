-- Staging -> marts reconciliation: every scenario row of each source document
-- reaches its fact exactly once, and amounts are preserved. Returns one row per
-- broken check. (RAW -> staging is covered by equal_row_count on every staging model.)

{% set checks = [
    ('sales order lines', 'stg_vbap', 'count(*)', 'fct_sales_order_lines', 'count(*)'),
    ('ordered qty', 'stg_vbap', 'sum(qty)', 'fct_sales_order_lines', 'sum(ordered_qty)'),
    ('delivery items', 'stg_lips', 'count(*)', 'fct_delivery_items', 'count(*)'),
    ('delivered qty', 'stg_lips', 'sum(qty)', 'fct_sales_order_lines', 'sum(delivered_qty)'),
    ('billing items', 'stg_vbrp', 'count(*)', 'fct_billing_items', 'count(*)'),
    ('revenue', 'stg_vbrp', 'sum(net_value_eur)', 'fct_billing_items', 'sum(revenue_eur)'),
    ('customer payments', 'stg_customer_payment', 'sum(amount_eur)', 'fct_customer_payments', 'sum(amount_eur)'),
    ('cost postings', 'stg_cost_posting', 'sum(amount_eur)', 'fct_cost_postings', 'sum(amount_eur)'),
    ('purchase order lines', 'stg_ekpo', 'count(*)', 'fct_purchase_order_lines', 'count(*)'),
    ('production orders', 'stg_afko', 'count(*)', 'fct_production_orders', 'count(*)'),
    ('inventory snapshots', 'stg_mard_snapshot', 'count(*)', 'fct_inventory_daily', 'count(*)'),
    ('goods movements', 'stg_mseg', 'count(*)', 'fct_goods_movements', 'count(*)'),
    ('goods movement value', 'stg_mseg', 'sum(value_eur)', 'fct_goods_movements', 'sum(value_eur)'),
    ('returns', 'stg_return', 'count(*)', 'fct_returns', 'count(*)'),
    ('credit memos', 'stg_credit_memo', 'sum(amount_eur)', 'fct_credit_memos', 'sum(amount_eur)'),
    ('vendor payments', 'stg_vendor_payment', 'sum(amount_eur)', 'fct_vendor_payments', 'sum(amount_eur)'),
    ('requisitions', 'stg_eban', 'count(*)', 'fct_purchase_requisitions', 'count(*)'),
    ('forecast weeks', 'stg_mpop_forecast', 'count(*)', 'fct_demand_forecast_weekly', 'count(*)'),
    ('document flow', 'stg_document_flow', 'count(*)', 'fct_document_flow', 'count(*)'),
] %}

{% for name, stg, stg_measure, fct, fct_measure in checks %}
select * from (select
    '{{ name }}' as check_name,
    (select {{ stg_measure }} from {{ ref(stg) }} where _src_run_id <> 'master' and not _is_exact_duplicate) as staging_value,
    (select {{ fct_measure }} from {{ ref(fct) }}) as mart_value
)
where staging_value is distinct from mart_value
{% if not loop.last %}union all{% endif %}
{% endfor %}
