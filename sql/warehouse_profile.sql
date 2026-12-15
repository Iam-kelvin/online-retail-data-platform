WITH payments_by_order AS (
    SELECT
        order_id,
        COUNT(*) FILTER (WHERE payment_status = 'successful') AS successes,
        BOOL_OR(payment_status = 'refunded') AS has_refund
    FROM analytics.stg_payments
    GROUP BY order_id
),
discounted_orders AS (
    SELECT
        order_id,
        SUM(quantity * unit_price) AS gross,
        SUM(quantity * unit_price * (1 - discount_pct / 100.0)) AS percentage_net,
        SUM(quantity * unit_price * (1 - discount_pct)) AS fractional_net
    FROM analytics.stg_order_items
    GROUP BY order_id
    HAVING BOOL_AND(quantity IS NOT NULL AND unit_price IS NOT NULL
                    AND discount_pct IS NOT NULL AND discount_pct BETWEEN 0 AND 100)
       AND MAX(discount_pct) > 0
),
comparison AS (
    SELECT
        COUNT(*) AS eligible,
        COUNT(*) FILTER (WHERE ABS(o.total_amount - d.gross) <= 0.01) AS gross_matches,
        COUNT(*) FILTER (WHERE ABS(o.total_amount - d.percentage_net) <= 0.01) AS percentage_matches,
        COUNT(*) FILTER (WHERE ABS(o.total_amount - d.fractional_net) <= 0.01) AS fractional_matches
    FROM discounted_orders d
    JOIN analytics.stg_orders o USING (order_id)
    WHERE o.total_amount IS NOT NULL
),
profile AS (
    SELECT
        'Country' AS section,
        COALESCE(country, '(missing)') AS item,
        COUNT(*) AS row_count
    FROM analytics.stg_addresses
    GROUP BY country

    UNION ALL
    SELECT 'State', COALESCE(state_key, '(missing)'), COUNT(*)
    FROM analytics.stg_addresses
    GROUP BY state_key

    UNION ALL
    SELECT 'Order status', COALESCE(status, '(missing)'), COUNT(*)
    FROM analytics.stg_orders
    GROUP BY status

    UNION ALL
    SELECT 'Payment method', COALESCE(payment_method, '(missing)'), COUNT(*)
    FROM analytics.stg_payments
    GROUP BY payment_method

    UNION ALL
    SELECT
        'Orders by payment outcome',
        COALESCE(o.status, '(missing)') || ' / ' ||
        CASE
            WHEN p.order_id IS NULL THEN 'no attempts'
            WHEN p.has_refund THEN 'refund recorded'
            WHEN p.successes > 1 THEN 'multiple successes'
            WHEN p.successes = 1 THEN 'one success'
            ELSE 'no success'
        END,
        COUNT(*)
    FROM analytics.stg_orders o
    LEFT JOIN payments_by_order p USING (order_id)
    GROUP BY 2

    UNION ALL
    SELECT 'Discount range', bucket, COUNT(*)
    FROM (
        SELECT CASE
            WHEN discount_pct IS NULL THEN 'missing'
            WHEN discount_pct < 0 OR discount_pct > 100 THEN 'outside 0 to 100'
            WHEN discount_pct = 0 THEN 'zero'
            WHEN discount_pct <= 1 THEN 'above 0 through 1'
            ELSE 'above 1 through 100'
        END AS bucket
        FROM analytics.stg_order_items
    ) ranges
    GROUP BY bucket

    UNION ALL
    SELECT 'Discount sample', discount_pct::text, frequency
    FROM (
        SELECT discount_pct, COUNT(*) AS frequency
        FROM analytics.stg_order_items
        WHERE discount_pct > 0
        GROUP BY discount_pct
        ORDER BY frequency DESC, discount_pct
        LIMIT 8
    ) samples

    UNION ALL
    SELECT 'Discount comparison', metric, n
    FROM comparison
    CROSS JOIN LATERAL (
        VALUES
            ('Eligible discounted orders', eligible),
            ('Matches full price', gross_matches),
            ('Matches if 10 means 10%', percentage_matches),
            ('Matches if 0.10 means 10%', fractional_matches)
    ) measures(metric, n)
)
SELECT section, item, row_count
FROM profile
ORDER BY section, item;
