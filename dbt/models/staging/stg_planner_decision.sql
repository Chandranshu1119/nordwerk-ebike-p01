with source as (

    select * from {{ source('p01_raw', 'planner_decision') }}

),

typed as (

    select
        {{ stg_text('run_id') }}                   as run_id,
        {{ stg_text('decision_id') }}              as decision_id,
        {{ stg_date('decided_on') }}               as decided_on,
        {{ stg_text('user_id') }}                  as user_id,
        {{ stg_text('decision_type') }}            as decision_type,
        {{ stg_text('po_id') }}                    as po_id,
        {{ stg_number('po_item', 0) }}             as po_item,
        {{ stg_text('sku_id') }}                   as sku_id,
        {{ stg_text('supplier_id') }}              as supplier_id,
        {{ stg_text('trigger') }}                  as decision_trigger,  -- raw "trigger" is a reserved word
        {{ stg_number('days_overdue', 0) }}        as days_overdue,
        {{ stg_number('blocked_prod_orders', 0) }} as blocked_prod_orders,
        {{ stg_text('decision') }}                 as decision,
        {{ stg_text('reason') }}                   as reason,
        {{ stg_number('freight_cost_eur', 6) }}    as freight_cost_eur,
        {{ stg_date('new_expected_date') }}        as new_expected_date,
        {{ stg_text('change_id') }}                as change_id,
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash(run_id, decision_id, decided_on, user_id, decision_type, po_id, po_item, sku_id, supplier_id, decision_trigger, days_overdue, blocked_prod_orders, decision, reason, freight_cost_eur, new_expected_date, change_id) as _row_hash
    from typed

)

select
    *,
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {{ is_parent_copy() }} as _is_parent_copy
from hashed
