{#
  Metadata-driven raw ingestion: COPY INTO RAW.<TABLE> from the S3 stage for
  every table in metadata/pipeline.yml (carried in the p01_raw source meta).

    dbt run-operation load_raw                                    # dry run: print the SQL
    dbt run-operation load_raw --args '{dry_run: false}'           # load all tables
    dbt run-operation load_raw --args '{tables: [afko, vbak], dry_run: false}'

  - Scenario tables load every raw/run_id=<RUN>/<FILE>; master tables load raw/master/<FILE>.
  - Columns are loaded as text under their lowercase names, plus _SRC_FILE and _LOADED_AT,
    which is exactly what the staging layer expects.
  - Idempotent at file level: files are copied into a temporary table first, and only
    files whose path is not yet in the table's _SRC_FILE are inserted. This does not rely
    on Snowflake's 64-day load history, and the existing RAW (not loaded by COPY) is safe.
    A changed file with an already-loaded path is not reloaded; delete its rows first.
  - Every table load is logged to <database>.OPS.PIPELINE_LOAD_LOG (created by ops/snowflake).
  Needs a role that can read the stage and insert into RAW (P01_LOADER, see ops/snowflake).
#}
{% macro load_raw(tables=none, dry_run=true, source_name='p01_raw') %}

    {%- set nodes = graph.sources.values() | selectattr('source_name', 'equalto', source_name) | list -%}
    {%- if nodes | length == 0 -%}
        {{ exceptions.raise_compiler_error("load_raw: no source " ~ source_name) }}
    {%- endif -%}
    {%- set first = nodes[0] -%}
    {%- set source_meta = first.source_meta if first.source_meta else (first.config.meta if first.config is defined else {}) -%}
    {%- set load = source_meta.load -%}
    {%- set fmt = load.file_format -%}
    {%- set log_table = first.database ~ '.OPS.PIPELINE_LOAD_LOG' -%}
    {%- set run_id = invocation_id -%}

    {%- if not dry_run -%}
        {% do run_query("create table if not exists " ~ log_table ~ " (
            run_id varchar, table_name varchar, scope varchar, pattern varchar,
            files_loaded number, rows_loaded number, errors_seen number,
            status varchar, message varchar, started_at timestamp_ltz, finished_at timestamp_ltz)") %}
    {%- endif -%}

    {%- for node in nodes | sort(attribute='name') -%}
        {%- set node_meta = node.config.meta if node.config is defined and node.config.meta else node.meta -%}
        {%- set spec = node_meta.pipeline -%}
        {%- if tables is none or node.name in tables -%}

            {%- set target_table = node.database ~ '.' ~ node.schema ~ '."' ~ node.name | upper ~ '"' -%}
            {%- set file_re = spec.load.file | replace('.', '[.]') -%}
            {%- if spec.load.scope == 'scenario' -%}
                {%- set pattern = '.*' ~ load.scenario_path ~ '[^/]+/' ~ file_re -%}
            {%- else -%}
                {%- set pattern = '.*' ~ load.master_path ~ file_re -%}
            {%- endif -%}
            {%- set cols = spec.columns | map(attribute='name') | list -%}

            {%- set ddl -%}
create table if not exists {{ target_table }} (
    {%- for c in cols %}
    "{{ c }}" varchar,
    {%- endfor %}
    _SRC_FILE varchar,
    _LOADED_AT timestamp_ltz
)
            {%- endset -%}

            {%- set tmp_table = node.database ~ '.' ~ node.schema ~ '."_LOAD_' ~ node.name | upper ~ '"' -%}
            {%- set copy -%}
create or replace temporary table {{ tmp_table }} like {{ target_table }};
copy into {{ tmp_table }} ({% for c in cols %}"{{ c }}", {% endfor %}_SRC_FILE, _LOADED_AT)
from (
    select {% for c in cols %}${{ loop.index }}, {% endfor %}metadata$filename, current_timestamp()
    from @{{ load.stage }}
)
pattern = '{{ pattern }}'
file_format = (
    type = {{ fmt.type }}
    skip_header = {{ fmt.skip_header }}
    field_optionally_enclosed_by = '{{ fmt.field_optionally_enclosed_by }}'
    empty_field_as_null = false
)
force = true
on_error = abort_statement
            {%- endset -%}
            {%- set merge -%}
insert into {{ target_table }}
select * from {{ tmp_table }}
where _SRC_FILE not in (select distinct _SRC_FILE from {{ target_table }} where _SRC_FILE is not null)
            {%- endset -%}

            {%- if dry_run -%}
                {{ log("-- " ~ node.name ~ " (" ~ spec.load.scope ~ ")\n" ~ ddl ~ ";\n" ~ copy ~ ";\n" ~ merge ~ ";\n", info=true) }}
            {%- else -%}
                {%- set started = modules.datetime.datetime.now().isoformat() -%}
                {% do run_query(ddl) %}
                {%- set statements = copy.split(';\n') -%}
                {% do run_query(statements[0]) %}
                {%- set result = run_query(statements[1]) -%}
                {%- set ns = namespace(files=0, errors=0) -%}
                {%- for row in result.rows -%}
                    {%- if 'rows_loaded' in result.column_names -%}
                        {%- set ns.files = ns.files + 1 -%}
                        {%- set ns.errors = ns.errors + (row['errors_seen'] or 0) -%}
                    {%- endif -%}
                {%- endfor -%}
                {%- set inserted = run_query(merge) -%}
                {%- set rows = inserted.rows[0][0] if inserted.rows else 0 -%}
                {% do run_query("drop table if exists " ~ tmp_table) %}
                {% do run_query("insert into " ~ log_table ~ " select '" ~ run_id ~ "', '" ~ node.name ~ "', '"
                    ~ spec.load.scope ~ "', '" ~ pattern ~ "', " ~ ns.files ~ ", " ~ rows ~ ", " ~ ns.errors
                    ~ ", 'LOADED', null, '" ~ started ~ "'::timestamp_ltz, current_timestamp()") %}
                {{ log(node.name ~ ": " ~ ns.files ~ " files read, " ~ rows ~ " new rows inserted", info=true) }}
            {%- endif -%}

        {%- endif -%}
    {%- endfor -%}

{% endmacro %}
