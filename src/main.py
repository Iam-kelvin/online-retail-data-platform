import logging
import time
from pathlib import Path

import pandas as pd
from dotenv import dotenv_values
from sqlalchemy import URL, create_engine, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.pool import NullPool

ROOT = Path(__file__).resolve().parents[1]
WAREHOUSE_NAME = "retail_dw"
FULL = {
    "categories": "category_id, category_name, description, created_at, updated_at",
    "products": (
        "product_id, category_id, sku, product_name, unit_price, cost_price, "
        "is_active, created_at, updated_at"
    ),
}


INCREMENTAL = {
    "customers": (
        "customer_id, first_name, last_name, email, phone, signup_date, "
        "is_active, created_at, updated_at"
    ),
    "addresses": (
        "address_id, customer_id, address_type, address_line, city, state, "
        "country, postal_code, is_default, created_at, updated_at"
    ),
    "orders": (
        "order_id, customer_id, shipping_address_id, order_date, status, "
        "total_amount, created_at, updated_at"
    ),
    "order_items": (
        "order_item_id, order_id, product_id, quantity, unit_price, "
        "discount_pct, created_at, updated_at"
    ),
    "payments": (
        "payment_id, order_id, payment_method, payment_status, amount, "
        "transaction_ref, paid_at, created_at, updated_at"
    ),
}
BATCH_SIZE = 500


class PipelineError(Exception):
    pass


def connect(role):
    env = dotenv_values(ROOT / ".env", interpolate=False)

    def setting(field):
        key = f"{role}_DB_{field}"
        if not env.get(key):
            raise ValueError(f"Missing {key} in .env")
        return env[key]

    host, database = setting("HOST"), setting("NAME")
    if role == "WAREHOUSE":
        if host not in ("localhost", "127.0.0.1", "::1") or database != WAREHOUSE_NAME:
            raise ValueError("The warehouse must be the local retail_dw database.")
    elif role != "SOURCE":
        raise ValueError("Unknown connection role.")

    url = URL.create(
        "postgresql+psycopg2", username=setting("USER"), password=setting("PASSWORD"),
        host=host, port=int(setting("PORT")), database=database,
    )
    options = {"connect_timeout": 10}
    if role == "SOURCE":
        options["sslmode"] = "require"
    engine = create_engine(url, connect_args=options, poolclass=NullPool, hide_parameters=True)
    for attempt in range(1, 4):
        try:
            return engine.connect()
        except OperationalError:
            logging.warning("%s connection attempt %d failed", role, attempt)
            if attempt == 3:
                raise
            time.sleep(2)


def refresh_catalog(source, warehouse):
    frames = {}
    for table, columns in FULL.items():
        query = text(f"SELECT {columns} FROM shop.{table}")
        frame = pd.read_sql_query(query, source, coerce_float=False)
        logging.info("shop.%s read=%d", table, len(frame))
        if frame.empty:
            raise PipelineError(f"Empty shop.{table}. Refresh cancelled.")
        frames[table] = frame

    warehouse.execute(text("TRUNCATE TABLE staging.products, staging.categories"))
    counts = {}
    for table, frame in frames.items():
        frame.to_sql(table, warehouse, schema="staging", if_exists="append", index=False)
        counts[table] = warehouse.scalar(text(f"SELECT COUNT(*) FROM staging.{table}"))
        if counts[table] != len(frame):
            raise PipelineError(f"Row count mismatch for staging.{table}.")
    return counts


def upsert_statement(table):
    columns = INCREMENTAL[table]
    names = columns.split(", ")
    key = names[0]
    values = ", ".join(f":{name}" for name in names)
    changes = ", ".join(f"{name} = EXCLUDED.{name}" for name in names[1:])
    return text(
        f"INSERT INTO staging.{table} ({columns}) VALUES ({values}) "
        f"ON CONFLICT ({key}) DO UPDATE SET {changes}"
    )


def load_changes(source, warehouse, table, previous, cutoff):
    columns = INCREMENTAL[table]
    key = columns.split(", ")[0]
    query = f"SELECT {columns} FROM shop.{table}"
    params = {}
    if previous is not None:
        query += " WHERE updated_at > :previous OR updated_at IS NULL"
        params["previous"] = previous
    query += f" ORDER BY updated_at NULLS FIRST, {key}"
    statement = text(query).execution_options(yield_per=BATCH_SIZE)
    upsert = upsert_statement(table)
    latest = previous
    count = 0
    batches = 0
    future_rows = 0

    with source.execute(statement, params) as result:
        for batch in result.mappings().partitions(BATCH_SIZE):
            if any(row["updated_at"] is None for row in batch):
                raise PipelineError(f"Missing updated_at in shop.{table}. Check the source.")
            rows = [dict(row) for row in batch]
            warehouse.execute(upsert, rows)
            future_rows += sum(row["updated_at"] > cutoff for row in rows)
            latest = min(rows[-1]["updated_at"], cutoff)
            count += len(rows)
            batches += 1

    logging.info("shop.%s read=%d batches=%d", table, count, batches)
    if future_rows:
        logging.warning(
            "shop.%s future_rows=%d watermark capped at %s",
            table, future_rows, cutoff.isoformat(),
        )
    warehouse.execute(
        text(
            "UPDATE etl.watermarks SET last_updated_at = :latest, "
            "source_cutoff = :cutoff, "
            "last_success_at = clock_timestamp() WHERE table_name = :table"
        ),
        {"latest": latest, "cutoff": cutoff, "table": table},
    )
    return count


def run_pipeline():
    with connect("WAREHOUSE") as warehouse, warehouse.begin():
        if warehouse.scalar(text("SELECT current_database()")) != WAREHOUSE_NAME:
            raise PipelineError("Wrong destination database.")
        warehouse.execute(text("SET LOCAL lock_timeout = '10s'"))
        marks = {row.table_name: row for row in warehouse.execute(text(
            "SELECT table_name, last_updated_at, source_cutoff FROM etl.watermarks "
            "ORDER BY table_name FOR UPDATE"
        ))}
        if not INCREMENTAL.keys() <= marks.keys():
            raise PipelineError("Missing watermark rows. Run sql/watermarks.sql in retail_dw.")

        with connect("SOURCE") as source, source.begin():
            source.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
            source.execute(text("SET LOCAL TIME ZONE 'UTC'"))
            cutoff = source.scalar(text("SELECT CURRENT_TIMESTAMP"))
            logging.info("Source transaction cutoff=%s", cutoff.isoformat())
            counts = {}
            for table in INCREMENTAL:
                mark = marks[table]
                previous = mark.last_updated_at
                if previous is not None and (
                    mark.source_cutoff is None
                    or previous > mark.source_cutoff
                    or previous > cutoff
                ):
                    logging.warning("Replaying shop.%s to repair an unverified watermark", table)
                    previous = None
                counts[table] = load_changes(source, warehouse, table, previous, cutoff)
            logging.info("Full refresh of categories and products")
            counts.update(refresh_catalog(source, warehouse))

    for table, count in counts.items():
        logging.info("staging.%s loaded=%d", table, count)


def main():
    (ROOT / "logs").mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
        handlers=[
            logging.FileHandler(ROOT / "logs" / "pipeline.log", encoding="utf-8"),
            logging.StreamHandler(),
        ],
    )
    logging.info("START retail staging load")
    try:
        run_pipeline()
    except Exception as exc:
        code = getattr(getattr(exc, "orig", None), "pgcode", None)
        detail = "Check the connection settings, staging tables and sql/watermarks.sql."
        if isinstance(exc, PipelineError) or (
            isinstance(exc, ValueError) and str(exc).startswith(("Missing ", "The warehouse"))
        ):
            detail = str(exc)
        logging.error("END failed error=%s SQLSTATE=%s %s", type(exc).__name__, code, detail)
        return 1
    logging.info("END retail staging load successful")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
