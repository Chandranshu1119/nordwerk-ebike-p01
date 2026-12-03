-- One row per simulation scenario: BASE plus the branches that fork from it.

with runs as (

    {{ master_rows('stg_runs') }}

),

calendar as (

    select
        min(date) as data_start_date,
        max(date) as data_end_date
    from {{ ref('stg_dim_date') }}

)

select
    runs.run_id                                              as scenario_id,
    runs.parent_run_id,
    runs.run_id = '{{ var("baseline_scenario") }}'           as is_baseline,
    runs.branch_date,
    -- BASE never forks; it is compared over the same window as its branches.
    min(runs.branch_date) over ()                            as comparison_start_date,
    runs.change_id,
    runs.levers,
    runs.description,
    calendar.data_start_date,
    calendar.data_end_date
from runs
cross join calendar
