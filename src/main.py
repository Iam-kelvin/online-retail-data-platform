import logging
import time
from pathlib import Path

import pandas as pd
from dotenv import dotenv_values
from sqlalchemy import URL, create_engine, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.pool import NullPool

ROOT = Path(__file__).resolve().parents[1]

COLUMNS = {
    "categories": "category_id, category_name, description, created_at, updated_at",
    "products": (
        "product_id, category_id, sku, product_name, unit_price, cost_price, "
        "is_active, created_at, updated_at"
    ),
}


def connect(role):
    env = dotenv_values(ROOT / ".env", interpolate=False)

    def setting(field):
        key = f"{role}_DB_{field}"
        if not env.get(key):
            raise ValueError(f"Missing {key} in .env")
        return env[key]

    host, database = setting("HOST"), setting("NAME")
    if role == "WAREHOUSE":
        if host not in ("localhost", "127.0.0.1", "::1") or database != "retail_dw":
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


def extract():
    frames = {}
    with connect("SOURCE") as source, source.begin():
        source.execute(text("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY"))
        for table, columns in COLUMNS.items():
            query = text(f"SELECT {columns} FROM shop.{table}")
            frame = pd.read_sql_query(query, source, coerce_float=False)
            logging.info("shop.%s read=%d", table, len(frame))
            if frame.empty:
                raise RuntimeError(f"Empty shop.{table}. Refresh cancelled for review.")
            frames[table] = frame
    return frames


def load(frames):
    with connect("WAREHOUSE") as warehouse, warehouse.begin():
        if warehouse.scalar(text("SELECT current_database()")) != "retail_dw":
            raise RuntimeError("Wrong destination database.")
        warehouse.execute(text("SET LOCAL lock_timeout = '10s'"))
        warehouse.execute(text("TRUNCATE TABLE staging.products, staging.categories"))
        for table in COLUMNS:
            frame = frames[table]
            frame.to_sql(table, warehouse, schema="staging", if_exists="append", index=False)
            count = warehouse.scalar(text(f"SELECT COUNT(*) FROM staging.{table}"))
            if count != len(frame):
                raise RuntimeError(f"Row count mismatch for staging.{table}.")
    for table in COLUMNS:
        logging.info("staging.%s loaded=%d", table, len(frames[table]))


def main():
    (ROOT / "logs").mkdir(exist_ok=True)
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s",
        handlers=[logging.FileHandler(ROOT / "logs" / "pipeline.log", encoding="utf-8"),
                  logging.StreamHandler()],
    )
    logging.info("START full refresh of categories and products")
    phase = "extract"
    try:
        frames = extract()
        phase = "load"
        load(frames)
    except Exception as exc:
        code = getattr(getattr(exc, "orig", None), "pgcode", None)
        detail = str(exc) if type(exc) is RuntimeError or (
            type(exc) is ValueError and str(exc).startswith(("Missing ", "The warehouse"))
        ) else "Check .env, database availability and table definitions."
        logging.error("END failed phase=%s error=%s SQLSTATE=%s %s",
                      phase, type(exc).__name__, code, detail)
        return 1
    logging.info("END full refresh successful")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
