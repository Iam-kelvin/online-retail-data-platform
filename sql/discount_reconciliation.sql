WITH lines AS (
    SELECT
        order_id,
        quantity,
        unit_price,
        discount_pct,
        unit_price * (1 - discount_pct / 100.0) AS net_unit_price
    FROM analytics.stg_order_items
),
totals AS (
    SELECT
        order_id,
        SUM(quantity * net_unit_price) AS unrounded_total,
        SUM(ROUND(quantity * net_unit_price, 2)) AS line_round,
        SUM(quantity * ROUND(net_unit_price, 2)) AS unit_round
    FROM lines
    GROUP BY order_id
    HAVING BOOL_AND(
        quantity IS NOT NULL
        AND unit_price IS NOT NULL
        AND discount_pct IS NOT NULL
        AND discount_pct BETWEEN 0 AND 100
    )
    AND MAX(discount_pct) > 0
),
payments AS (
    SELECT order_id, SUM(amount) AS paid
    FROM analytics.stg_payments
    WHERE payment_status = 'successful'
    GROUP BY order_id
)
SELECT
    o.order_id,
    o.status,
    o.total_amount AS recorded,
    ROUND(t.unrounded_total, 2) AS order_round,
    t.line_round,
    t.unit_round,
    TRIM_SCALE(o.total_amount - t.unrounded_total) AS raw_gap,
    p.paid
FROM analytics.stg_orders o
JOIN totals t USING (order_id)
LEFT JOIN payments p USING (order_id)
WHERE o.total_amount IS NOT NULL
  AND ABS(o.total_amount - t.unrounded_total) > 0.01
ORDER BY o.order_id;
