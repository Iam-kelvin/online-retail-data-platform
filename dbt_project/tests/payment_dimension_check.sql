select f.payment_id
from {{ ref('fact_payments') }} as f
join {{ ref('stg_orders') }} as o on f.order_id = o.order_id
left join {{ ref('dim_customers') }} as c on f.customer_key = c.customer_key
left join {{ ref('dim_geography') }} as g on f.geography_key = g.geography_key
left join {{ ref('dim_date') }} as attempted on f.attempt_date_key = attempted.date_key
left join {{ ref('dim_date') }} as paid on f.paid_date_key = paid.date_key
where o.customer_id is distinct from c.customer_id
   or o.shipping_address_id is distinct from g.address_id
   or (f.created_at at time zone 'Africa/Lagos')::date is distinct from attempted.calendar_date
   or (f.paid_at at time zone 'Africa/Lagos')::date is distinct from paid.calendar_date
