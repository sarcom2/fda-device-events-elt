-- Plain calendar dimension built with dbt_utils.date_spine. It covers a wider
-- window than the data so date_received always resolves to a row here.
with spine as (
    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('2022-01-01' as date)",
        end_date="cast('2025-01-01' as date)"
    ) }}
),

days as (
    select cast(date_day as date) as date_day from spine
)

select
    {{ dbt_utils.generate_surrogate_key(['date_day']) }} as date_sk,
    date_day,
    extract(year from date_day)   as year,
    extract(month from date_day)  as month,
    extract(day from date_day)    as day_of_month,
    date_trunc('month', date_day) as month_start
from days
