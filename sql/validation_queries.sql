SELECT
    'categories' AS table_name,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT category_id) AS unique_rows,
    COUNT(*) - COUNT(DISTINCT category_id) AS duplicates
FROM staging.categories

UNION ALL

SELECT
    'products',
    COUNT(*),
    COUNT(DISTINCT product_id),
    COUNT(*) - COUNT(DISTINCT product_id)
FROM staging.products;