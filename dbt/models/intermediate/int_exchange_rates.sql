-- Daily exchange rates. Grain: rate_date, from_currency, to_currency.

select
    date                     as rate_date,
    from_currency,
    to_currency,
    rate                     as exchange_rate
from ({{ master_rows('stg_exchange_rates') }})
