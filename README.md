# Online Retail Data Platform

This project turns seven read-only retail tables in Supabase into a local PostgreSQL warehouse. Python loads the source records, dbt builds the analytics tables, and five SQL queries explore sales, products, customer behaviour and payment outcomes.

**15 December 2026 snapshot** · 1,500 orders · 3,651 order lines · 1,583 payment attempts · 81 passing data tests

[Analysis queries](sql/analysis_queries.sql) · [Data quality](docs/data_quality.md) · [Warehouse ERD](docs/warehouse_erd.md) · [dbt lineage](docs/dbt_lineage.png) · [Failure recovery](docs/failure_recovery.md)

## What the data shows

| Question | Finding from the snapshot |
| --- | --- |
| How did sales change each month? | Merchandise revenue rose for five consecutive months from June through October, peaking at 7,491,610 in October. November fell 33.42%. December covers only part of the month. |
| Which products led their categories? | Product 16 led Electronics and Blender led Home & Kitchen. The query returns the top five products in each of eight categories. |
| How concentrated was customer spending? | The 100 Gold customers generated 59.19% of merchandise revenue. Tiers group distinct positive spending levels so customers with equal spend stay together. Customers with no spend fall into Bronze. |
| Which payment methods had the highest success rates? | Pay on delivery recorded 249 successes in 313 attempts (79.55%). Bank transfer followed at 277 of 349 (79.37%). Across all methods, 1,222 of 1,583 attempts succeeded (77.20%). |
| When did returning customers outnumber new customers? | June was the first month, with 41 returning and 35 new customers. In October, 72 of 91 active customers had bought in an earlier month. |

Monthly revenue and customer lifetime values both totalled **46,304,535** across the available history. Revenue includes valid discounted lines on completed orders without a recorded refund. Fourteen completed orders had no recorded payment attempt, so sales and confirmed collections can differ.

## Architecture

```mermaid
flowchart TD
    S["Supabase · shop schema"] --> P["Python · pandas and SQLAlchemy"]
    P --> W["Local PostgreSQL · staging"]
    P --> M["etl.watermarks"]
    W --> V["Seven dbt staging views"]
    V --> I["Order lines and order summary"]
    V --> D["Four dimensions"]
    R["state_regions seed"] --> D
    I --> F["fact_order_items"]
    D --> F
    D --> A["fact_payments"]
    V --> A
    F --> Q["SQL analysis"]
    A --> Q
```

The [Python loader](src/main.py) uses one read-only source transaction. It refreshes categories and products in full. For customers, addresses, orders, order items and payments, it reads up to 500 rows per batch and updates staging by primary key. Staging changes and the five watermarks commit together.

The first load reads all rows. Later loads select records with an `updated_at` newer than the last saved timestamp. Missing timestamps stop the load. Hard deletes and changes that do not advance the timestamp can go undetected.

### Why Python for extraction and loading?

I chose Python because it gave me direct control over incremental loading, batch processing and error handling. SQLAlchemy manages database connections and transactions, while pandas handles the smaller catalogue tables.

This approach allowed me to process large tables in batches of 500 rows, track changes using watermarks, prevent duplicate records through upserts and recover from failed runs without advancing the watermarks prematurely.

## Run locally

Use Windows Command Prompt. Start in the folder where you want to clone the repository, then run subsequent commands from the project root. The recorded run used Python 3.10.11, PostgreSQL 13, dbt Core 1.12.8 and dbt-postgres 1.11.0. You need Git, a local PostgreSQL instance, pgAdmin and authorised read-only access to the source.

### 1. Set up Python

```bat
git clone https://github.com/Iam-kelvin/online-retail-data-platform.git
cd online-retail-data-platform
if not exist dbt_project\run_dbt.py git switch development
python -m venv .venv
.venv\Scripts\activate.bat
python -m pip install -r requirements.txt
dbt --version
```

If you already have a working checkout, activate its virtual environment and continue from there.

### 2. Configure the connections

Create a local `.env` in the repository root, using `.env.example` as a starting point if available. Replace the placeholders below. Use the Supabase **session pooler** host, port and full read-only username supplied for the project. The loader requires SSL for this connection. Keep the populated file out of Git.

```dotenv
SOURCE_DB_HOST=<session_pooler_host>
SOURCE_DB_PORT=<session_pooler_port>
SOURCE_DB_NAME=<source_database>
SOURCE_DB_USER=<read_only_username>
SOURCE_DB_PASSWORD='<source_password>'

WAREHOUSE_DB_HOST=localhost
WAREHOUSE_DB_PORT=5432
WAREHOUSE_DB_NAME=retail_dw
WAREHOUSE_DB_USER=<local_postgres_user>
WAREHOUSE_DB_PASSWORD='<local_password>'
```

Run `git check-ignore .env` and confirm it prints `.env` before adding credentials. Use your local PostgreSQL port if it differs from 5432. The [dbt runner](dbt_project/run_dbt.py) reads the warehouse settings and creates a temporary profile for each command.

### 3. Initialise the warehouse

In pgAdmin, create the local database `retail_dw` with the warehouse user as its owner. Open the Query Tool on that database and execute these files in order.

1. [warehouse_ddl.sql](sql/warehouse_ddl.sql) creates the staging and analytics schemas and seven staging tables.
2. [watermarks.sql](sql/watermarks.sql) initialises five tracking rows in `etl.watermarks`.

### 4. Load and validate staging

```bat
python src\main.py
```

Wait for `END retail staging load successful`. Run [validation_queries.sql](sql/validation_queries.sql) in pgAdmin. Check for seven rows, zero duplicate IDs, five `OK` watermarks and two `N/A` entries for the full refresh tables.

### 5. Build and test the warehouse

```bat
python dbt_project\run_dbt.py debug
python dbt_project\run_dbt.py build
```

The build loads the regional seed, runs the models and executes the tests in dependency order. The recorded build passed all 97 steps across 15 models, one seed and 81 data tests. To run each phase separately, use the following commands.

```bat
python dbt_project\run_dbt.py seed
python dbt_project\run_dbt.py run
python dbt_project\run_dbt.py test
```

Run [payment_validation.sql](sql/payment_validation.sql) in pgAdmin. Expect zero differences by status, matching totals and zero duplicate payment IDs. Open [analysis_queries.sql](sql/analysis_queries.sql) and execute each statement separately to see its result and interpretation.

### 6. Explore lineage

```bat
python dbt_project\run_dbt.py docs generate
python dbt_project\run_dbt.py docs serve --host 127.0.0.1 --port 8080
```

Open [dbt Docs](http://127.0.0.1:8080/) and select the lineage graph. Press **Ctrl+C** in the terminal to stop the server.

![dbt lineage from the retail sources and regional seed through the warehouse models and tests](docs/dbt_lineage.png)

## Reruns and recovery

For a normal refresh, repeat the Python load and the dbt build. Check `logs/pipeline.log` for start and end times, row counts, batch counts and errors. With unchanged data, the five incremental staging tables load zero new rows. The two catalogue tables still refresh.

The incremental payment model compares the local payment rows and dimension keys with the existing fact table. It replaces changed rows by `payment_id`. The unchanged rerun affected zero payment rows.

The loader makes up to three connection attempts. If a warehouse lock blocks the run for ten seconds, the loader stops. Resolve the lock before rerunning. The [recovery test](docs/failure_recovery.md) documents the observed failure and successful retry.

## Warehouse design

Each row in `fact_order_items` represents one order line. Each row in `fact_payments` represents one payment attempt. An order with three lines and two attempts would produce six rows in a direct join, doubling the sales total. The `int_order_summary` view aggregates each side separately before combining the totals by order.

The two facts share customer, geography and calendar dimensions. Products apply only to order lines. A single calendar supports order, payment attempt and paid dates in Lagos time. The [warehouse design notes](docs/warehouse_erd.md) explain the logical keys and reporting rules.

```mermaid
erDiagram
    direction LR
    dim_products ||..o{ fact_order_items : "product"
    dim_customers ||..o{ fact_order_items : "buyer"
    dim_geography |o..o{ fact_order_items : "ship to"
    dim_date ||..o{ fact_order_items : "order date"
    dim_customers ||..o{ fact_payments : "buyer"
    dim_geography |o..o{ fact_payments : "ship to"
    dim_date |o..o{ fact_payments : "attempt date"
    dim_date |o..o{ fact_payments : "paid date"

    dim_products {
        text product_key PK
        bigint product_id UK
        text sku
        text product_name
        integer category_id
        text category_name
        numeric catalog_unit_price
        numeric cost_price
        boolean is_price_invalid
        boolean is_active
    }

    dim_customers {
        text customer_key PK
        bigint customer_id UK
        text customer_name
        date signup_date
        boolean is_active
        boolean is_email_missing
        boolean is_email_shared
        boolean is_phone_missing
    }

    dim_geography {
        text geography_key PK
        bigint address_id UK
        text city
        text state_key
        text state_name
        text country
        text region
    }

    dim_date {
        integer date_key PK
        date calendar_date UK
        integer calendar_year
        integer quarter_number
        integer month_number
        text month_name
        date month_start
        integer day_of_week
        text day_name
        boolean is_weekend
    }

    fact_order_items {
        bigint order_item_id PK
        bigint order_id
        integer date_key FK
        text customer_key FK
        text product_key FK
        text geography_key FK
        text order_status
        text reconciliation_status
        boolean is_total_invalid
        boolean has_successful_payment
        boolean has_refund
        integer quantity
        numeric unit_price
        numeric discount_pct
        boolean is_quantity_invalid
        boolean is_price_invalid
        boolean is_discount_invalid
        numeric gross_amount
        numeric discount_amount
        numeric net_line_amount
        numeric merchandise_revenue
    }

    fact_payments {
        bigint payment_id PK
        bigint order_id
        text customer_key FK
        text geography_key FK
        integer attempt_date_key FK
        integer paid_date_key FK
        text payment_method
        text payment_status
        boolean is_successful
        numeric amount
        boolean is_amount_invalid
        timestamptz created_at
        timestamptz paid_at
        timestamptz updated_at
    }
```
