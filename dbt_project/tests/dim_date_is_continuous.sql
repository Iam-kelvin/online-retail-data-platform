select
    min(calendar_date) as first_date,
    max(calendar_date) as last_date,
    count(distinct calendar_date) as days_present
from {{ ref('dim_date') }}
having count(*) = 0
    or count(distinct calendar_date) <> max(calendar_date) - min(calendar_date) + 1
