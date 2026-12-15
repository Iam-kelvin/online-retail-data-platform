select
    p.payment_id as staging_id,
    f.payment_id as fact_id
from {{ ref('stg_payments') }} as p
full join {{ ref('fact_payments') }} as f on p.payment_id = f.payment_id
where p.payment_id is null
   or f.payment_id is null
   or p.order_id is distinct from f.order_id
   or p.payment_status is distinct from f.payment_status
   or p.payment_method is distinct from f.payment_method
   or p.amount is distinct from f.amount
   or p.is_amount_invalid is distinct from f.is_amount_invalid
   or p.updated_at is distinct from f.updated_at
   or p.created_at is distinct from f.created_at
   or p.paid_at is distinct from f.paid_at
   or (p.payment_status = 'successful') is distinct from f.is_successful
