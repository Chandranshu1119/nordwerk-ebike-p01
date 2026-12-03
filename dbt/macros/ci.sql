{#
  Drop every schema of a CI run (DBT_CI_PR_<n>_*). Called by the CI workflow
  after the build, pass or fail. Refuses to run outside the ci target.
  dbt run-operation drop_ci_schemas --target ci
#}
{% macro drop_ci_schemas() %}
    {% if target.name != 'ci' %}
        {{ exceptions.raise_compiler_error("drop_ci_schemas only runs on the ci target") }}
    {% endif %}
    {% set prefix = target.schema | upper %}
    {% if not prefix.startswith('DBT_CI_') %}
        {{ exceptions.raise_compiler_error("drop_ci_schemas: refusing to drop schemas for " ~ prefix) }}
    {% endif %}
    {% set schemas = run_query(
        "select schema_name from " ~ target.database ~ ".information_schema.schemata "
        ~ "where startswith(schema_name, '" ~ prefix ~ "_')") %}
    {% for row in schemas.rows %}
        {% do run_query("drop schema if exists " ~ target.database ~ "." ~ row[0] ~ " cascade") %}
        {{ log("dropped " ~ row[0], info=true) }}
    {% endfor %}
{% endmacro %}
