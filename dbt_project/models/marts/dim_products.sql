{{ config(materialized='table') }}

select
    md5('product:' || p.product_id::text) as product_key,
    p.product_id,
    p.sku,
    p.product_name,
    p.category_id,
    c.category_name,
    p.unit_price as catalog_unit_price,
    p.cost_price,
    p.is_price_invalid,
    p.is_active
from {{ ref('stg_products') }} as p
left join {{ ref('stg_categories') }} as c
    on p.category_id = c.category_id
