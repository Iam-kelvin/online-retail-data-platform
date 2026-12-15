{{ config(materialized='view') }}

select
    category_id,
    nullif(trim(category_name), '') as category_name,
    nullif(trim(description), '') as description,
    created_at,
    updated_at
from {{ source('retail', 'categories') }}
