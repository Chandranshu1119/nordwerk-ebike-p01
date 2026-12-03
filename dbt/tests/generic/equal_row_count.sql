{#
  Fails when the model and compare_model have different row counts. Used to
  reconcile every staging model with its RAW table (nothing dropped, nothing added).
#}
{% test equal_row_count(model, compare_model) %}
select model_rows, compare_rows
from (
    select
        (select count(*) from {{ model }})         as model_rows,
        (select count(*) from {{ compare_model }}) as compare_rows
)
where model_rows <> compare_rows
{% endtest %}
