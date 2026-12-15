{{ config(materialized='view') }}

with items as (
    select
        order_id,
        count(*) as line_count,
        count(*) filter (where net_line_amount is null) as invalid_line_count,
        case when count(net_line_amount) = count(*)
            then sum(net_line_amount)
        end as item_total
    from {{ ref('int_order_lines') }}
    group by order_id
),
payments as (
    select
        order_id,
        count(*) as payment_attempts,
        count(*) filter (where payment_status = 'successful') as successful_payments,
        sum(amount) filter (where payment_status = 'successful') as successful_amount,
        bool_or(payment_status = 'refunded') as has_refund
    from {{ ref('stg_payments') }}
    group by order_id
)

select
    o.order_id,
    o.customer_id,
    o.shipping_address_id,
    (o.order_date at time zone 'Africa/Lagos')::date as order_date,
    o.status as source_status,
    case when o.status = 'complete' then 'completed' else o.status end as order_status,
    o.is_total_invalid,
    o.total_amount as recorded_total,
    coalesce(i.line_count, 0) as line_count,
    coalesce(i.invalid_line_count, 0) as invalid_line_count,
    i.item_total,
    o.total_amount - i.item_total as order_gap,
    case
        when o.total_amount is null or i.item_total is null then 'uncheckable'
        when abs(o.total_amount - i.item_total) > 0.01 then 'mismatch'
        else 'matched'
    end as reconciliation_status,
    coalesce(p.payment_attempts, 0) as payment_attempts,
    coalesce(p.successful_payments, 0) as successful_payments,
    p.successful_amount,
    coalesce(p.has_refund, false) as has_refund
from {{ ref('stg_orders') }} as o
left join items as i on o.order_id = i.order_id
left join payments as p on o.order_id = p.order_id
