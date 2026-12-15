{{ config(materialized='view') }}

with lines as (
    select
        order_item_id,
        order_id,
        product_id,
        quantity,
        unit_price,
        discount_pct,
        is_quantity_invalid,
        is_price_invalid,
        discount_pct is null or discount_pct not between 0 and 100 as is_discount_invalid,
        quantity * unit_price as gross_amount
    from {{ ref('stg_order_items') }}
)

select
    *,
    case when not is_discount_invalid
        then gross_amount * (1 - discount_pct / 100.0)
    end as net_line_amount
from lines
