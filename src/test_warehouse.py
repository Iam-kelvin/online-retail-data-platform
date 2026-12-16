import os
import psycopg2
from dotenv import load_dotenv
from contextlib import closing

load_dotenv()

try:
    with closing(psycopg2.connect(
        host=os.getenv("WAREHOUSE_DB_HOST"),
        port=os.getenv("WAREHOUSE_DB_PORT"),
        dbname=os.getenv("WAREHOUSE_DB_NAME"),
        user=os.getenv("WAREHOUSE_DB_USER"),
        password=os.getenv("WAREHOUSE_DB_PASSWORD"),
        connect_timeout=10
    )) as conn:

        print("Warehouse connection successful!")

        with conn.cursor() as cursor:
            cursor.execute("SELECT current_database();")
            print("Database:", cursor.fetchone()[0])

            cursor.execute("""
                SELECT table_name
                FROM information_schema.tables
                WHERE table_schema = 'staging'
                AND table_type = 'BASE TABLE'
                ORDER BY table_name;
            """)

            tables = cursor.fetchall()

            print("Total staging tables:", len(tables))

            for table in tables:
                print("-", table[0])

except psycopg2.Error as error:
    print("Connection failed:", error)