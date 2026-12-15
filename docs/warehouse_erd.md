# Online retail warehouse

The `analytics` schema in `retail_dw` contains two star schemas that share dimensions. Use `fact_order_items` for sales and `fact_payments` for payment outcomes. Both share the customer, geography and date dimensions. Only order items link to products.

## Grain and measures

| Fact table | One row represents | How to report it |
| --- | --- | --- |
| `fact_order_items` | One order line identified by `order_item_id`, even when the quantity exceeds one | Sum `merchandise_revenue` for sales. Count distinct `order_id` values for orders. |
| `fact_payments` | One payment attempt identified by `payment_id`, including retries | Divide the count of successful attempts by the count of all attempts for the success rate. |

## Entity relationship diagram

The diagram shows the logical keys that dbt tests. **PK** identifies one row, **FK** links to a dimension and **UK** marks another unique identifier. A circle marks an optional relationship. A fork marks the side that can have many rows.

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

## Why the facts are separate

An order with three lines and two payment attempts would produce six rows in a direct join on `order_id`. Summing those rows would count each line twice and each attempt three times. The `int_order_summary` view groups lines and payments separately before combining them at one row per order. Use it to reconcile order totals and payments.

## Reporting rules

- **Sales.** Valid lines on completed orders without a recorded refund contribute their discounted transaction price multiplied by quantity. The model treats `complete` and `completed` alike. It keeps invalid lines for review and excludes their amounts from revenue. A missing successful payment is flagged separately.
- **Order differences.** In the December 2026 snapshot, order 200 had discounted lines totalling 50,250. Both the recorded order total and the successful payment were 51,750. The unexplained 1,500 stays in `int_order_summary.order_gap` and contributes nothing to product revenue.
- **Dates.** The calendar uses integer keys in `YYYYMMDD` format and converts timestamps to Lagos time. The order line uses the order date. Payment attempts use `created_at` for the attempt date and `paid_at` for the paid date when available.
- **Dimension keys.** Customer, product and geography keys are stable hashes of their respective entity prefixes and source IDs. Each address has its own geography key. Shipping geography can be absent. Customers who share an email remain separate.
- **History.** Dimensions reflect the latest attributes. The order line retains the transaction price, so changes to the catalogue price do not alter historical sales.
