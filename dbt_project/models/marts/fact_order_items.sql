{{ config(materialized='table') }}

select
    l.order_item_id,
    l.order_id,
    d.date_key,
    c.customer_key,
    p.product_key,
    g.geography_key,
    o.order_status,
    o.reconciliation_status,
    o.is_total_invalid,
    o.successful_payments > 0 as has_successful_payment,
    o.has_refund,
    l.quantity,
    l.unit_price,
    l.discount_pct,
    l.is_quantity_invalid,
    l.is_price_invalid,
    l.is_discount_invalid,
    l.gross_amount,
    l.gross_amount - l.net_line_amount as discount_amount,
    l.net_line_amount,
    case
        when o.order_status = 'completed' and not o.has_refund then l.net_line_amount
    end as merchandise_revenue
from {{ ref('int_order_lines') }} as l
left join {{ ref('int_order_summary') }} as o on l.order_id = o.order_id
left join {{ ref('dim_customers') }} as c on o.customer_id = c.customer_id
left join {{ ref('dim_products') }} as p on l.product_id = p.product_id
left join {{ ref('dim_geography') }} as g on o.shipping_address_id = g.address_id
left join {{ ref('dim_date') }} as d on o.order_date = d.calendar_date
