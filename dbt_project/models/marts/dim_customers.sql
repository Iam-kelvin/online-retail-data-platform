{{ config(materialized='table') }}

select
    md5('customer:' || customer_id::text) as customer_key,
    customer_id,
    customer_name,
    signup_date,
    is_active,
    is_email_missing,
    is_email_shared,
    is_phone_missing
from {{ ref('stg_customers') }}
