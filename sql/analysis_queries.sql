WITH monthly_revenue AS (
    SELECT
        d.month_start,
        COALESCE(SUM(f.merchandise_revenue), 0) AS revenue
    FROM analytics.dim_date AS d
    LEFT JOIN analytics.fact_order_items AS f ON f.date_key = d.date_key
    WHERE d.date_key BETWEEN
        (SELECT MIN(date_key) FROM analytics.fact_order_items)
        AND (SELECT MAX(date_key) FROM analytics.fact_order_items)
    GROUP BY d.month_start
),
monthly_comparison AS (
    SELECT
        month_start,
        revenue,
        LAG(revenue) OVER (ORDER BY month_start) AS previous_revenue
    FROM monthly_revenue
)
SELECT
    month_start,
    ROUND(revenue, 2) AS revenue,
    ROUND(previous_revenue, 2) AS previous_revenue,
    ROUND(revenue - previous_revenue, 2) AS revenue_change,
    ROUND(100.0 * (revenue - previous_revenue) / NULLIF(previous_revenue, 0), 2) AS change_pct,
    CASE
        WHEN previous_revenue IS NULL THEN 'First month in the order history.'
        WHEN revenue = previous_revenue THEN 'Revenue was unchanged from the previous month.'
        WHEN previous_revenue = 0 THEN 'Revenue rose from zero, so percentage growth is undefined.'
        WHEN revenue > previous_revenue THEN 'Revenue increased from the previous month.'
        ELSE 'Revenue decreased from the previous month.'
    END AS interpretation
FROM monthly_comparison
ORDER BY month_start;


WITH product_revenue AS (
    SELECT
        p.category_id,
        p.category_name,
        p.product_id,
        p.product_name,
        SUM(f.merchandise_revenue) AS revenue
    FROM analytics.fact_order_items AS f
    JOIN analytics.dim_products AS p ON p.product_key = f.product_key
    WHERE f.merchandise_revenue IS NOT NULL
    GROUP BY p.category_id, p.category_name, p.product_id, p.product_name
),
ranked_products AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY category_id ORDER BY revenue DESC, product_id
        ) AS category_rank,
        SUM(revenue) OVER (PARTITION BY category_id) AS category_revenue
    FROM product_revenue
)
SELECT
    category_name,
    category_rank,
    product_id,
    product_name,
    ROUND(revenue, 2) AS revenue,
    CASE
        WHEN category_revenue = 0 THEN 'This category generated no revenue.'
        ELSE FORMAT('This product generated %s%% of category revenue.',
                    ROUND(100.0 * revenue / category_revenue, 2))
    END AS interpretation
FROM ranked_products
WHERE category_rank <= 5
ORDER BY category_name, category_id, category_rank;


WITH customer_value AS (
    SELECT
        c.customer_id,
        COUNT(DISTINCT f.order_id) AS orders,
        COALESCE(SUM(f.merchandise_revenue), 0) AS lifetime_value
    FROM analytics.dim_customers AS c
    LEFT JOIN analytics.fact_order_items AS f
        ON c.customer_key = f.customer_key
        AND f.merchandise_revenue IS NOT NULL
    GROUP BY c.customer_id
),
spending_levels AS (
    SELECT
        lifetime_value,
        NTILE(3) OVER (ORDER BY lifetime_value DESC) AS spending_group
    FROM customer_value
    WHERE lifetime_value > 0
    GROUP BY lifetime_value
),
customer_tiers AS (
    SELECT
        c.customer_id,
        c.orders,
        c.lifetime_value,
        CASE s.spending_group
            WHEN 1 THEN 'Gold'
            WHEN 2 THEN 'Silver'
            ELSE 'Bronze'
        END AS tier
    FROM customer_value AS c
    LEFT JOIN spending_levels AS s ON s.lifetime_value = c.lifetime_value
)
SELECT
    customer_id,
    orders,
    ROUND(lifetime_value, 2) AS lifetime_value,
    tier,
    CASE
        WHEN orders = 0 THEN 'No qualifying purchases in the available history.'
        WHEN SUM(lifetime_value) OVER () = 0 THEN 'No merchandise revenue in the available history.'
        ELSE FORMAT('%s customers generated %s%% of total revenue.', tier,
                    ROUND(100.0 * SUM(lifetime_value) OVER (PARTITION BY tier)
                          / SUM(lifetime_value) OVER (), 2))
    END AS interpretation
FROM customer_tiers
ORDER BY lifetime_value DESC, customer_id;


WITH payment_rates AS (
    SELECT
        payment_method,
        COUNT(*) AS attempts,
        COUNT(*) FILTER (WHERE is_successful) AS successful
    FROM analytics.fact_payments
    GROUP BY payment_method
),
rate_comparison AS (
    SELECT
        *,
        100.0 * successful / attempts AS method_pct,
        100.0 * SUM(successful) OVER () / SUM(attempts) OVER () AS overall_pct
    FROM payment_rates
)
SELECT
    payment_method,
    attempts,
    successful,
    ROUND(method_pct, 2) AS success_rate_pct,
    ROUND(overall_pct, 2) AS overall_rate_pct,
    CASE
        WHEN ROUND(method_pct - overall_pct, 2) = 0 THEN 'Within 0.01 percentage points of the overall rate.'
        ELSE FORMAT('%s percentage points %s the overall rate.',
                    ROUND(ABS(method_pct - overall_pct), 2),
                    CASE WHEN method_pct > overall_pct THEN 'above' ELSE 'below' END)
    END AS interpretation
FROM rate_comparison
ORDER BY method_pct DESC, payment_method;


WITH order_months AS (
    SELECT DISTINCT month_start
    FROM analytics.dim_date
    WHERE date_key BETWEEN
        (SELECT MIN(date_key) FROM analytics.fact_order_items)
        AND (SELECT MAX(date_key) FROM analytics.fact_order_items)
),
customer_months AS (
    SELECT DISTINCT f.customer_key, d.month_start
    FROM analytics.fact_order_items AS f
    JOIN analytics.dim_date AS d ON d.date_key = f.date_key
    WHERE f.merchandise_revenue IS NOT NULL
),
purchase_history AS (
    SELECT
        customer_key,
        month_start,
        MIN(month_start) OVER (PARTITION BY customer_key) AS first_month
    FROM customer_months
),
monthly_customers AS (
    SELECT
        m.month_start,
        COUNT(*) FILTER (WHERE h.first_month = m.month_start) AS new_customers,
        COUNT(*) FILTER (WHERE h.first_month < m.month_start) AS returning_customers
    FROM order_months AS m
    LEFT JOIN purchase_history AS h ON h.month_start = m.month_start
    GROUP BY m.month_start
)
SELECT
    month_start,
    new_customers,
    returning_customers,
    new_customers + returning_customers AS active_customers,
    CASE
        WHEN new_customers + returning_customers = 0 THEN 'No qualifying purchases this month.'
        ELSE FORMAT('%s%% of active customers had purchased in an earlier month.',
                    ROUND(100.0 * returning_customers / (new_customers + returning_customers), 2))
    END AS interpretation
FROM monthly_customers
ORDER BY month_start;
