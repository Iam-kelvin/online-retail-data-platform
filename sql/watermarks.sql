BEGIN;

DO $guard$
BEGIN
    IF current_database() <> 'retail_dw' THEN
        RAISE EXCEPTION 'Run this script in retail_dw. Current database is %.', current_database();
    END IF;
END;
$guard$;

CREATE SCHEMA IF NOT EXISTS etl;

CREATE TABLE IF NOT EXISTS etl.watermarks (
    table_name TEXT PRIMARY KEY,
    last_updated_at TIMESTAMPTZ,
    last_success_at TIMESTAMPTZ
);

INSERT INTO etl.watermarks (table_name)
VALUES
    ('customers'),
    ('addresses'),
    ('orders'),
    ('order_items'),
    ('payments')
ON CONFLICT (table_name) DO NOTHING;

COMMIT;

SELECT table_name, last_updated_at, last_success_at
FROM etl.watermarks
ORDER BY table_name;
