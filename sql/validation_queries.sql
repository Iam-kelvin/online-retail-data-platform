WITH counts (table_name, total_rows, unique_ids, latest_update) AS (
    SELECT 'addresses', COUNT(*), COUNT(DISTINCT address_id), MAX(updated_at)
    FROM staging.addresses

    UNION ALL
    SELECT 'categories', COUNT(*), COUNT(DISTINCT category_id), MAX(updated_at)
    FROM staging.categories

    UNION ALL
    SELECT 'customers', COUNT(*), COUNT(DISTINCT customer_id), MAX(updated_at)
    FROM staging.customers

    UNION ALL
    SELECT 'order_items', COUNT(*), COUNT(DISTINCT order_item_id), MAX(updated_at)
    FROM staging.order_items

    UNION ALL
    SELECT 'orders', COUNT(*), COUNT(DISTINCT order_id), MAX(updated_at)
    FROM staging.orders

    UNION ALL
    SELECT 'payments', COUNT(*), COUNT(DISTINCT payment_id), MAX(updated_at)
    FROM staging.payments

    UNION ALL
    SELECT 'products', COUNT(*), COUNT(DISTINCT product_id), MAX(updated_at)
    FROM staging.products
)
SELECT
    c.table_name,
    c.total_rows,
    c.total_rows - c.unique_ids AS duplicate_ids,
    CASE
        WHEN c.table_name IN ('categories', 'products') THEN 'N/A'
        WHEN w.last_success_at IS NOT NULL
         AND w.source_cutoff IS NOT NULL
         AND (
             (c.total_rows = 0 AND w.last_updated_at IS NULL)
             OR (c.latest_update IS NOT NULL
                 AND w.last_updated_at = LEAST(c.latest_update, w.source_cutoff))
         ) THEN 'OK'
        ELSE 'CHECK'
    END AS watermark_status,
    SUM(c.total_rows) OVER () AS all_rows,
    c.latest_update AS latest_staged,
    w.last_updated_at AS saved_watermark,
    w.source_cutoff
FROM counts AS c
LEFT JOIN etl.watermarks AS w ON w.table_name = c.table_name
ORDER BY c.table_name;
