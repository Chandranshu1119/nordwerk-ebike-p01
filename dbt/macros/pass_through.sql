{# Thin pass-through with explicit columns, read from the source at compile time (no SELECT *). #}
{% macro pass_through(table_name) -%}
  {%- set rel = source('p01_raw', table_name) -%}
  {%- if execute -%}
    {%- set cols = adapter.get_columns_in_relation(rel) | map(attribute='name') | list -%}
  {%- else -%}
    {%- set cols = ['placeholder'] -%}
  {%- endif -%}
select
  {% for c in cols %}{{ c }}{{ "," if not loop.last }}
  {% endfor %}
from {{ rel }}
{%- endmacro %}
