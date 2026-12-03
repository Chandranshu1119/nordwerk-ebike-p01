select
    date                                   as calendar_date,
    year,
    month,
    date_trunc('month', date)::date        as month_start,
    iso_week_start,
    weekday,
    is_workday = 1                         as is_workday
from ({{ master_rows('stg_dim_date') }})
