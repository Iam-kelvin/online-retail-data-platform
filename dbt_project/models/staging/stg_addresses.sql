{{ config(materialized='view') }}

select
    address_id,
    customer_id,
    lower(nullif(trim(address_type), '')) as address_type,
    nullif(trim(address_line), '') as address_line,
    nullif(trim(city), '') as city,
    nullif(trim(state), '') as state,
    upper(nullif(trim(state), '')) as state_key,
    upper(nullif(trim(country), '')) as country,
    nullif(trim(postal_code), '') as postal_code,
    is_default,
    created_at,
    updated_at
from {{ source('retail', 'addresses') }}
