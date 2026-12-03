-- Calendar dimension.
select
    calendar_date,
    year,
    month,
    month_start,
    iso_week_start,
    weekday,
    is_workday
from {{ ref('int_calendar') }}
