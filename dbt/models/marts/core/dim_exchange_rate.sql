-- Daily exchange rates. Grain: rate_date, from_currency, to_currency.
select
    rate_date,
    from_currency,
    to_currency,
    exchange_rate
from {{ ref('int_exchange_rates') }}
