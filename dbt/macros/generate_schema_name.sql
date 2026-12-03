{#
  Schema per environment: <ENV>_<LAYER>. The environment prefix is the target's
  schema in profiles.yml:
    dev   schema DEV       -> DEV_STAGING,  DEV_INTERMEDIATE,  DEV_MARTS
    prod  schema PROD      -> PROD_STAGING, PROD_INTERMEDIATE, PROD_MARTS
    ci    schema CI_PR_<n> -> CI_PR_12_STAGING, ... (dropped after the run)
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {#- One engine everywhere: CI and prod run dbt-core 1.12 (requirements.txt). -#}
    {%- if not dbt_version.startswith('1.12.') -%}
        {{ exceptions.raise_compiler_error("This project runs on dbt-core 1.12 (found " ~ dbt_version ~ "). Use the repo environment: python -m venv .venv && .venv/bin/pip install -r requirements.txt, then .venv/bin/dbt") }}
    {%- endif -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema | upper }}
    {%- else -%}
        {{ target.schema | upper }}_{{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
