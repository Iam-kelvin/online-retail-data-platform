{{ config(materialized='table') }}

with event_dates as (
    select signup_date as event_date
    from {{ ref('stg_customers') }}

    union all

    select (order_date at time zone 'Africa/Lagos')::date
    from {{ ref('stg_orders') }}

    union all

    select (created_at at time zone 'Africa/Lagos')::date
    from {{ ref('stg_payments') }}

    union all

    select (paid_at at time zone 'Africa/Lagos')::date
    from {{ ref('stg_payments') }}
),
bounds as (
    select min(event_date) as first_date, max(event_date) as last_date
    from event_dates
),
calendar as (
    select first_date + day_offset as calendar_date
    from bounds
    cross join lateral generate_series(0, last_date - first_date) as days(day_offset)
)

select
    to_char(calendar_date, 'YYYYMMDD')::integer as date_key,
    calendar_date,
    extract(year from calendar_date)::integer as calendar_year,
    extract(quarter from calendar_date)::integer as quarter_number,
    extract(month from calendar_date)::integer as month_number,
    to_char(calendar_date, 'FMMonth') as month_name,
    date_trunc('month', calendar_date::timestamp)::date as month_start,
    extract(isodow from calendar_date)::integer as day_of_week,
    to_char(calendar_date, 'FMDay') as day_name,
    extract(isodow from calendar_date) in (6, 7) as is_weekend
from calendar
