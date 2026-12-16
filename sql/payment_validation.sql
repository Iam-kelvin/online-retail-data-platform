WITH staged AS (
    SELECT payment_status, COUNT(*) AS staged_rows
    FROM analytics.stg_payments
    GROUP BY payment_status
),
facts AS (
    SELECT payment_status, COUNT(*) AS fact_rows
    FROM analytics.fact_payments
    GROUP BY payment_status
),
counts AS (
    SELECT
        payment_status AS status,
        COALESCE(staged_rows, 0) AS staged,
        COALESCE(fact_rows, 0) AS loaded
    FROM staged
    FULL JOIN facts USING (payment_status)
    UNION ALL
    SELECT
        'TOTAL',
        (SELECT COUNT(*) FROM analytics.stg_payments),
        (SELECT COUNT(*) FROM analytics.fact_payments)
    UNION ALL
    SELECT
        'Duplicate IDs',
        (SELECT COUNT(*) - COUNT(DISTINCT payment_id) FROM analytics.stg_payments),
        (SELECT COUNT(*) - COUNT(DISTINCT payment_id) FROM analytics.fact_payments)
)
SELECT status, staged, loaded, loaded - staged AS difference
FROM counts
ORDER BY CASE status WHEN 'TOTAL' THEN 1 WHEN 'Duplicate IDs' THEN 2 ELSE 0 END, status;
