BEGIN;

DO $guard$
BEGIN
    IF current_database() <> 'retail_dw' THEN
        RAISE EXCEPTION 'Open the Query Tool on retail_dw. Current database is %.', current_database();
    END IF;
END;
$guard$;

CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS analytics;


CREATE TABLE IF NOT EXISTS staging.categories (
    category_id         INT PRIMARY KEY,
    category_name       TEXT,
    description         TEXT,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.customers (
    customer_id         BIGINT PRIMARY KEY,
    first_name          TEXT,
    last_name           TEXT,
    email               TEXT,
    phone               TEXT,
    signup_date         DATE,
    is_active           BOOLEAN,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.addresses (
    address_id          BIGINT PRIMARY KEY,
    customer_id         BIGINT,
    address_type        TEXT,
    address_line        TEXT,
    city                TEXT,
    state               TEXT,
    country             TEXT,
    postal_code         TEXT,
    is_default          BOOLEAN,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.products (
    product_id          BIGINT PRIMARY KEY,
    category_id         INT,
    sku                 TEXT,
    product_name        TEXT,
    unit_price          NUMERIC,
    cost_price          NUMERIC,
    is_active           BOOLEAN,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.orders (
    order_id            BIGINT PRIMARY KEY,
    customer_id         BIGINT,
    shipping_address_id BIGINT,
    order_date          TIMESTAMPTZ,
    status              TEXT,
    total_amount        NUMERIC,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.order_items (
    order_item_id       BIGINT PRIMARY KEY,
    order_id            BIGINT,
    product_id          BIGINT,
    quantity            INT,
    unit_price          NUMERIC,
    discount_pct        NUMERIC,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS staging.payments (
    payment_id          BIGINT PRIMARY KEY,
    order_id            BIGINT,
    payment_method      TEXT,
    payment_status      TEXT,
    amount              NUMERIC,
    transaction_ref     TEXT,
    paid_at             TIMESTAMPTZ,
    created_at          TIMESTAMPTZ,
    updated_at          TIMESTAMPTZ
);

COMMIT;

SELECT current_database() AS database_name, table_schema, table_name
FROM information_schema.tables
WHERE table_schema = 'staging'
  AND table_type = 'BASE TABLE'
  AND table_name IN (
      'addresses', 'categories', 'customers', 'order_items',
      'orders', 'payments', 'products'
  )
ORDER BY table_name;
