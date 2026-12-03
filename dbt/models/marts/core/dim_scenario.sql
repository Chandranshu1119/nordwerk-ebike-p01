-- Scenario dimension: BASE and the branches, with what each one changes.
select
    scenario_id,
    parent_run_id          as parent_scenario_id,
    is_baseline,
    branch_date,
    comparison_start_date,
    change_id,
    levers,
    description            as scenario_description,
    data_start_date,
    data_end_date
from {{ ref('int_scenarios') }}
