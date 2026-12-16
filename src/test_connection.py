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
            cursor.execute("SELECT COUNT(*) FROM shop.customers;")
            result = cursor.fetchone()

            print("Total customers:", result[0])

except psycopg2.Error as error:
    print("Database error:", type(error).__name__)
    print("Error code:", error.pgcode)