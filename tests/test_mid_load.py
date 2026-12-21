"""Run from the repository root with python tests/test_mid_load.py."""

import sys
import unittest
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch
from time import perf_counter
from uuid import uuid4

from sqlalchemy import create_engine, event
from sqlalchemy.exc import IntegrityError
from sqlalchemy.pool import NullPool

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from src import main as loader


@contextmanager
def disposable_database():
    name = "retail_rollback_" + uuid4().hex
    with loader.connect("WAREHOUSE") as admin:
        admin.execution_options(isolation_level="AUTOCOMMIT")
        url = admin.engine.url.set(database=name)
        admin.exec_driver_sql(f'CREATE DATABASE "{name}" TEMPLATE template0')
        try:
            engine = create_engine(url, poolclass=NullPool, hide_parameters=True)
            try:
                with engine.connect() as conn:
                    if conn.exec_driver_sql("SELECT current_database()").scalar_one() != name:
                        raise RuntimeError("Unexpected test database")
                    for filename in ("warehouse_ddl.sql", "watermarks.sql"):
                        sql = (ROOT / "sql" / filename).read_text(encoding="utf-8-sig")
                        conn.exec_driver_sql(
                            sql.replace("retail_dw", name), execution_options={"no_parameters": True}
                        )
                    conn.commit()
                yield engine
            finally:
                engine.dispose()
        finally:
            admin.exec_driver_sql(f'DROP DATABASE "{name}"')
            print("Removed disposable database", name, flush=True)


def seed(engine):
    with engine.begin() as conn:
        conn.exec_driver_sql("CREATE SCHEMA shop")
        for table in (*loader.INCREMENTAL, *loader.FULL):
            conn.exec_driver_sql(f"CREATE TABLE shop.{table} (LIKE staging.{table} INCLUDING ALL)")
        conn.exec_driver_sql("""
            INSERT INTO shop.categories (category_id, category_name) VALUES (1, 'Test');
            INSERT INTO shop.products (product_id, category_id, product_name) VALUES (1, 1, 'Test');
            INSERT INTO shop.customers (customer_id, first_name, updated_at)
                VALUES (1, 'Before', '2020-01-01 00:00:00+00');
            INSERT INTO shop.order_items (order_item_id, quantity, updated_at)
                VALUES (1, 1, '2020-01-01 00:00:00+00');
        """)


def snapshot(engine):
    result = {}
    with engine.connect() as conn:
        for table in (*loader.INCREMENTAL, *loader.FULL):
            result[table] = conn.exec_driver_sql(f"SELECT * FROM staging.{table} ORDER BY 1").all()
        result["watermarks"] = conn.exec_driver_sql("SELECT * FROM etl.watermarks ORDER BY 1").all()
    return result


class MidLoadTest(unittest.TestCase):
    def test_rollback_and_retry(self):
        with disposable_database() as engine:
            seed(engine)

            def local_connect(role):
                self.assertIn(role, ("SOURCE", "WAREHOUSE"))
                return engine.connect()

            with patch.object(loader, "WAREHOUSE_NAME", engine.url.database), \
                    patch.object(loader, "connect", local_connect):
                self.exercise_load(engine)

    def exercise_load(self, engine):
        loader.run_pipeline()
        before = snapshot(engine)
        self.assertEqual(len(before["watermarks"]), 5)
        self.assertEqual(len(before["order_items"]), 1)
        print("Baseline saved. One order item and five watermark rows.", flush=True)
        with engine.begin() as conn:
            conn.exec_driver_sql("""
                UPDATE shop.customers SET first_name = 'After', updated_at = '2020-01-02 00:00:00+00';
                UPDATE shop.order_items SET quantity = 2, updated_at = '2020-01-02 00:00:00+00';
                INSERT INTO shop.order_items (order_item_id, quantity, updated_at)
                    SELECT i, 2, '2020-01-02 00:00:00+00' FROM generate_series(2, 501) i;
                ALTER TABLE staging.order_items ADD CONSTRAINT reject_item_501
                    CHECK (order_item_id <> 501);
            """)

        observed = []

        def inspect_batch(conn, cursor, statement, parameters, context, executemany):
            if statement.startswith("INSERT INTO staging.order_items "):
                row = conn.exec_driver_sql("""
                    SELECT (SELECT count(*) FROM staging.order_items WHERE quantity = 2),
                           (SELECT first_name FROM staging.customers WHERE customer_id = 1),
                           (SELECT last_updated_at = '2020-01-02 00:00:00+00'
                            FROM etl.watermarks WHERE table_name = 'customers')
                """).one()
                observed.append(tuple(row))
                print(f"Before failure: changed items={row[0]}, customer={row[1]}, "
                      f"customer watermark advanced={row[2]}", flush=True)

        event.listen(engine, "after_cursor_execute", inspect_batch)
        start = perf_counter()
        try:
            with self.assertRaises(IntegrityError) as error:
                loader.run_pipeline()
        finally:
            event.remove(engine, "after_cursor_execute", inspect_batch)
        elapsed = perf_counter() - start
        self.assertEqual(error.exception.orig.pgcode, "23514")
        self.assertEqual(error.exception.orig.diag.constraint_name, "reject_item_501")
        self.assertEqual(observed, [(500, "After", True)])
        print(f"Expected failure on item 501 in batch two (SQLSTATE 23514) after {elapsed:.3f}s.", flush=True)
        self.assertEqual(snapshot(engine), before)
        print("PASS rollback. All seven staging tables and five watermarks match the baseline.", flush=True)

        with engine.begin() as conn:
            conn.exec_driver_sql("ALTER TABLE staging.order_items DROP CONSTRAINT reject_item_501")
        start = perf_counter()
        loader.run_pipeline()
        elapsed = perf_counter() - start
        after = snapshot(engine)
        self.assertEqual(len(after["order_items"]), 501)
        with engine.connect() as conn:
            for table in ("customers", "order_items"):
                source_rows = conn.exec_driver_sql(f"SELECT * FROM shop.{table} ORDER BY 1").all()
                self.assertEqual(after[table], source_rows)
                self.assertTrue(conn.exec_driver_sql(f"""
                    SELECT last_updated_at = (SELECT max(updated_at) FROM shop.{table})
                           AND last_updated_at <= source_cutoff
                    FROM etl.watermarks WHERE table_name = '{table}'
                """).scalar_one())
        print(f"PASS retry in {elapsed:.3f}s. Verified 501 items, customer and both watermarks.", flush=True)


if __name__ == "__main__":
    unittest.main(verbosity=2)
