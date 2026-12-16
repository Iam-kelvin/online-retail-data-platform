select
    s.order_item_id as source_id,
    f.order_item_id as fact_id
from {{ ref('stg_order_items') }} as s
full join {{ ref('fact_order_items') }} as f on s.order_item_id = f.order_item_id
where s.order_item_id is null
   or f.order_item_id is null
   or s.order_id is distinct from f.order_id
