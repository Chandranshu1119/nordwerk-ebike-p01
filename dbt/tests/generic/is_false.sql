{# Returns the rows where a boolean flag is true. Use with severity: warn for data-quality flags. #}
{% test is_false(model, column_name) %}

select *
from {{ model }}
where {{ column_name }}

{% endtest %}
