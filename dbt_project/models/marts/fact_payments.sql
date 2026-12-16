{{ config(
    materialized='incremental',
    unique_key='payment_id',
    incremental_strategy='delete+insert',
    on_schema_change='fail',
    indexes=[{'columns': ['payment_id'], 'unique': true}]
) }}

with attempts as (
    select
        p.payment_id,
        p.order_id,
        c.customer_key,
        g.geography_key,
        attempted.date_key as attempt_date_key,
        paid.date_key as paid_date_key,
        p.payment_method,
        p.payment_status,
        p.payment_status = 'successful' as is_successful,
        p.amount,
        p.is_amount_invalid,
        p.created_at,
        p.paid_at,
        p.updated_at
    from {{ ref('stg_payments') }} as p
    left join {{ ref('stg_orders') }} as o on p.order_id = o.order_id
    left join {{ ref('dim_customers') }} as c on o.customer_id = c.customer_id
    left join {{ ref('dim_geography') }} as g on o.shipping_address_id = g.address_id
    left join {{ ref('dim_date') }} as attempted
        on (p.created_at at time zone 'Africa/Lagos')::date = attempted.calendar_date
    left join {{ ref('dim_date') }} as paid
        on (p.paid_at at time zone 'Africa/Lagos')::date = paid.calendar_date
)

select * from attempts

{% if is_incremental() %}
except all
select
    payment_id,
    order_id,
    customer_key,
    geography_key,
    attempt_date_key,
    paid_date_key,
    payment_method,
    payment_status,
    is_successful,
    amount,
    is_amount_invalid,
    created_at,
    paid_at,
    updated_at
from {{ this }}
{% endif %}
