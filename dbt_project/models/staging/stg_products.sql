{{ config(materialized='view') }}

select
    product_id,
    category_id,
    nullif(trim(sku), '') as sku,
    nullif(trim(product_name), '') as product_name,
    case when unit_price > 0 then unit_price end as unit_price,
    unit_price is null or unit_price <= 0 as is_price_invalid,
    cost_price,
    is_active,
    created_at,
    updated_at
from {{ source('retail', 'products') }}
