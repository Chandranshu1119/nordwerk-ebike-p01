{#
  Staging helpers. RAW stores every business column as text under a lowercase,
  quoted name ("run_id"), so source columns are always referenced quoted.
#}

{# Trimmed text; empty string becomes NULL. #}
{% macro stg_text(column) -%}
    nullif(trim({{ adapter.quote(column) }}), '')
{%- endmacro %}

{# Text to NUMBER(38, scale). Unparseable values become NULL (TRY_), never an error. #}
{% macro stg_number(column, scale=0) -%}
    try_to_number({{ stg_text(column) }}, 38, {{ scale }})
{%- endmacro %}

{# Text (ISO yyyy-mm-dd) to DATE. #}
{% macro stg_date(column) -%}
    try_to_date({{ stg_text(column) }})
{%- endmacro %}

{#
  Scenario folder the row was loaded from: raw/run_id=<RUN>/... gives <RUN>,
  raw/master/... gives 'master'. This is the scenario a row belongs to.
#}
{% macro src_run_id() -%}
    coalesce(regexp_substr(_src_file, 'run_id=([^/]+)', 1, 1, 'e', 1), 'master')
{%- endmacro %}

{# Second and later copies of an identical row within the same file. #}
{% macro is_exact_duplicate() -%}
    row_number() over (partition by _row_hash, _src_file order by _loaded_at) > 1
{%- endmacro %}

{#
  Row inherited from the parent run: a branch folder repeats BASE history from
  before the branch date, still labelled run_id = 'BASE'. Keep these rows to see a
  scenario's full timeline; drop them when comparing or summing across runs.
#}
{% macro is_parent_copy() -%}
    (_src_file not like '%/master/%' and run_id <> {{ src_run_id() }})
{%- endmacro %}
