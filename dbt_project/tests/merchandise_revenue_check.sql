select f.order_item_id
from {{ ref('fact_order_items') }} as f
join {{ ref('stg_order_items') }} as l on f.order_item_id = l.order_item_id
join {{ ref('int_order_summary') }} as o on f.order_id = o.order_id
where f.merchandise_revenue is distinct from
    case
        when o.source_status in ('complete', 'completed')
            and not o.has_refund
            and l.discount_pct between 0 and 100
        then l.quantity * l.unit_price * (100 - l.discount_pct) / 100.0
    end
