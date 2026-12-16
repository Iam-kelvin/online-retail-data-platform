{{ config(materialized='view') }}

with cleaned as (
    select
        customer_id,
        nullif(trim(first_name), '') as first_name,
        nullif(trim(last_name), '') as last_name,
        lower(nullif(trim(email), '')) as email,
        nullif(trim(phone), '') as phone,
        signup_date,
        is_active,
        created_at,
        updated_at
    from {{ source('retail', 'customers') }}
)

select
    customer_id,
    first_name,
    last_name,
    nullif(concat_ws(' ', first_name, last_name), '') as customer_name,
    email,
    phone,
    email is null as is_email_missing,
    phone is null as is_phone_missing,
    email is not null and count(*) over (partition by email) > 1 as is_email_shared,
    signup_date,
    is_active,
    created_at,
    updated_at
from cleaned
