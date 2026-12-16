{{ config(materialized='view') }}

select
    payment_id,
    order_id,
    lower(nullif(trim(payment_method), '')) as payment_method,
    lower(nullif(trim(payment_status), '')) as payment_status,
    amount,
    amount is null or amount <= 0 as is_amount_invalid,
    nullif(trim(transaction_ref), '') as transaction_ref,
    paid_at,
    created_at,
    updated_at
from {{ source('retail', 'payments') }}
