{#
  Schema per environment (dbt convention):
    prod:      the layer name as-is      -> STAGING, INTERMEDIATE, MARTS
    dev / ci:  <target schema>_<layer>   -> DBT_<USER>_STAGING, DBT_CI_PR_12_MARTS, ...
  So developers and pull requests never write into production schemas.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- elif target.name == 'prod' -%}
        {{ custom_schema_name | trim | upper }}
    {%- else -%}
        {{ target.schema }}_{{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
