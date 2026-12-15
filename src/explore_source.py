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
                            SELECT 'customers', COUNT(*) FROM shop.customers
                            UNION ALL
                            SELECT 'categories', COUNT(*) FROM shop.categories
                            UNION ALL
                            SELECT 'addresses', COUNT(*) FROM shop.addresses
                            UNION ALL
                            SELECT 'products', COUNT(*) FROM shop.products
                            UNION ALL
                            SELECT 'orders', COUNT(*) FROM shop.orders
                            UNION ALL
                            SELECT 'order_items', COUNT(*) FROM shop.order_items
                            UNION ALL
                            SELECT 'payments', COUNT(*) FROM shop.payments;
                        """)

                        results = cursor.fetchall()

                        print("\nSOURCE DATABASE SUMMARY")
                        print("-" * 35)

                        for table, count in results:
                            print(f"{table:<20} {count:>10,}")

except psycopg2.Error as error:
    print("Database error:", type(error).__name__)
    print("Error code:", error.pgcode)