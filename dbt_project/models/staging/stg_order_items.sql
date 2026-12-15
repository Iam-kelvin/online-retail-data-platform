{{ config(materialized='view') }}

select
    order_item_id,
    order_id,
    product_id,
    case when quantity > 0 then quantity end as quantity,
    quantity is null or quantity <= 0 as is_quantity_invalid,
    case when unit_price > 0 then unit_price end as unit_price,
    unit_price is null or unit_price <= 0 as is_price_invalid,
    discount_pct,
    created_at,
    updated_at
from {{ source('retail', 'order_items') }}
