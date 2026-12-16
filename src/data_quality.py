import os
import psycopg2
from dotenv import load_dotenv
from contextlib import closing

load_dotenv()

try:
    with closing(psycopg2.connect(
        host=os.getenv("SOURCE_DB_HOST"),
        port=os.getenv("SOURCE_DB_PORT"),
        dbname=os.getenv("SOURCE_DB_NAME"),
        user=os.getenv("SOURCE_DB_USER"),
        password=os.getenv("SOURCE_DB_PASSWORD"),
        sslmode="require",
        connect_timeout=10
    )) as conn:

        conn.set_session(readonly=True)
        print("Connection successful!")

        with conn.cursor() as cursor:
            cursor.execute("""
                SELECT 'Missing emails', COUNT(*)
                FROM shop.customers
                WHERE email IS NULL OR TRIM(email) = ''

                UNION ALL

                SELECT 'Missing phone numbers', COUNT(*)
                FROM shop.customers
                WHERE phone IS NULL OR TRIM(phone) = ''

                UNION ALL

                SELECT 'Duplicate email groups', COUNT(*)
                FROM (
                    SELECT LOWER(TRIM(email))
                    FROM shop.customers
                    WHERE email IS NOT NULL
                      AND TRIM(email) <> ''
                    GROUP BY LOWER(TRIM(email))
                    HAVING COUNT(*) > 1
                ) AS duplicates

                UNION ALL

                SELECT 'Orders with multiple payments', COUNT(*)
                FROM (
                    SELECT order_id
                    FROM shop.payments
                    WHERE order_id IS NOT NULL
                    GROUP BY order_id
                    HAVING COUNT(*) > 1
                ) AS multiple_payments
                UNION ALL

                SELECT 'Non-positive product prices', COUNT(*)
                FROM shop.products
                WHERE unit_price <= 0

                UNION ALL

                SELECT 'Missing product prices', COUNT(*)
                FROM shop.products
                WHERE unit_price IS NULL

                UNION ALL

                SELECT 'Invalid quantities', COUNT(*)
                FROM shop.order_items
                WHERE quantity <= 0 OR quantity IS NULL

                UNION ALL

                SELECT 'Invalid order item prices', COUNT(*)
                FROM shop.order_items
                WHERE unit_price <= 0 OR unit_price IS NULL

                UNION ALL

                SELECT 'Negative order totals', COUNT(*)
                FROM shop.orders
                WHERE total_amount < 0

                UNION ALL

                SELECT 'Non-positive payment amounts', COUNT(*)
                FROM shop.payments
                WHERE amount <= 0

                UNION ALL

                SELECT 'Missing payment statuses', COUNT(*)
                FROM shop.payments
                WHERE payment_status IS NULL
                   OR TRIM(payment_status) = ''

                UNION ALL

                SELECT 'Payment status - ' || payment_status,
                       COUNT(*)
                FROM shop.payments
                WHERE NULLIF(TRIM(payment_status), '') IS NOT NULL
                GROUP BY payment_status;
            """)

            results = cursor.fetchall()

            print("\nDATA QUALITY REPORT")
            print("-" * 50)

            for issue, count in results:
                print(f"{issue:<35} {count:>10,}")

except psycopg2.Error as error:
    print("Database error:", type(error).__name__)
    print("Error code:", error.pgcode)