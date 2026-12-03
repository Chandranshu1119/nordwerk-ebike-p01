{#
  Builds a staging model from pipeline metadata (metadata/pipeline.yml, copied
  into the source's meta by scripts/generate_dbt_from_metadata.py).

  source -> typed (one cast per column, by metadata type) -> hashed (scenario
  folder + row hash) -> flags (exact duplicate, parent copy, _dq_<rule>).
#}
{% macro stage_source(table_name, source_name='p01_raw') %}

{%- set relation = source(source_name, table_name) -%}

{%- if not execute -%}
select 1 as _not_compiled
{%- else -%}

{%- set nodes = graph.sources.values()
        | selectattr('source_name', 'equalto', source_name)
        | selectattr('name', 'equalto', table_name)
        | list -%}
{%- if nodes | length != 1 -%}
    {{ exceptions.raise_compiler_error("stage_source: no metadata for source " ~ source_name ~ "." ~ table_name) }}
{%- endif -%}
{%- set node_meta = (nodes[0].config.meta if nodes[0].config is defined and nodes[0].config.meta else nodes[0].meta) -%}
{%- set spec = node_meta.pipeline -%}
{%- set columns = spec.columns -%}
{%- set output_names = [] -%}
{%- set post_hash = [] -%}
{%- for col in columns -%}
    {%- set out = col.alias or col.name -%}
    {%- do output_names.append(out) -%}
    {%- if col.post_hash == 'upper' -%}{%- do post_hash.append('upper(' ~ out ~ ') as ' ~ out) -%}{%- endif -%}
{%- endfor -%}
{%- set has_run_id = 'run_id' in (columns | map(attribute='name') | list) -%}

with source as (

    select * from {{ relation }}

),

typed as (

    select
{%- for col in columns %}
        {% if col.type == 'number' -%}
            {{ stg_number(col.name, col.scale) }}
        {%- elif col.type == 'date' -%}
            {{ stg_date(col.name) }}
        {%- elif col.type == 'text' -%}
            {{ stg_text(col.name) }}
        {%- else -%}
            {{ exceptions.raise_compiler_error("stage_source: unknown type " ~ col.type ~ " for " ~ table_name ~ "." ~ col.name) }}
        {%- endif %} as {{ col.alias or col.name }},
{%- endfor %}
        _src_file,
        _loaded_at
    from source

),

hashed as (

    select
        *,
        {{ src_run_id() }} as _src_run_id,
        hash({{ output_names | join(', ') }}) as _row_hash
    from typed

)

select
    *{% if post_hash %} replace ({{ post_hash | join(', ') }}){% endif %},
    {{ is_exact_duplicate() }} as _is_exact_duplicate,
    {% if has_run_id %}{{ is_parent_copy() }}{% else %}false{% endif %} as _is_parent_copy
{%- for rule in spec.dq_rules or [] %},
    ({{ rule.expression }}) as _dq_{{ rule.name }}
{%- endfor %}
from hashed

{%- endif -%}
{% endmacro %}
