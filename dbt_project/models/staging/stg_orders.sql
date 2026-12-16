{{ config(materialized='view') }}

select
    order_id,
    customer_id,
    shipping_address_id,
    order_date,
    lower(nullif(trim(status), '')) as status,
    case when total_amount >= 0 then total_amount end as total_amount,
    total_amount is null or total_amount < 0 as is_total_invalid,
    created_at,
    updated_at
from {{ source('retail', 'orders') }}
