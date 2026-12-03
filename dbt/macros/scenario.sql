{#
  Scenario-scoped rows of a staging model.

  Every run folder (raw/run_id=<RUN>/) holds that scenario's complete timeline:
  BASE history up to the fork date plus the scenario's own rows after it. So a
  scenario is simply _src_run_id, and inside one scenario nothing is double
  counted. Exact duplicate rows in the extract are dropped here, once.
#}
{% macro scenario_rows(model_name) -%}
    select
        *,
        _src_run_id as scenario_id
    from {{ ref(model_name) }}
    where _src_run_id <> 'master'
      and not _is_exact_duplicate
{%- endmacro %}

{# Master data (no scenario): exact duplicates dropped. #}
{% macro master_rows(model_name) -%}
    select *
    from {{ ref(model_name) }}
    where not _is_exact_duplicate
{%- endmacro %}

{# Share of a numerator over a denominator, NULL when there is nothing to measure. #}
{% macro safe_ratio(numerator, denominator, scale=4) -%}
    round({{ numerator }} / nullif({{ denominator }}, 0), {{ scale }})
{%- endmacro %}
