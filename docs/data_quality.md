# Retail data quality report

The 15 December 2026 snapshot covered seven source tables, including 1,500 orders, 3,651 order lines and 1,583 payment attempts. The pipeline preserves the source values in PostgreSQL staging. The dbt views clean and flag records for analysis.

## Findings and treatment

| Finding | How the warehouse handles it |
| --- | --- |
| Among 310 customers, 15 lacked an email and 12 lacked a phone number. Ten email addresses appeared against multiple customer IDs. | `stg_customers` trims contact details, lowercases email and converts blank strings to nulls. It flags missing and shared details. Each customer keeps a separate identity based on `customer_id`. |
| Five order lines had invalid quantities. | `stg_order_items` flags missing or nonpositive quantities and sets them to null. The lines remain in the fact table but contribute no revenue. An order with an invalid line is marked `uncheckable` for reconciliation. |
| One order had a negative total. | `stg_orders` flags the total and sets it to null. The order stays available for review. Valid lines can still contribute to sales under the revenue rule below. |
| The source used both `complete` (68 orders) and `completed` (891 orders). | `int_order_summary` keeps the original status label alongside a standardised `completed` status for all 959 orders. |
| 99 orders had multiple payment attempts. | `fact_payments` keeps each distinct `payment_id`. The order summary groups attempts by order before joining them to line totals, so retries cannot multiply sales. |
| 14 completed orders and 2 shipped orders had no recorded payment attempt. | The order summary records zero attempts. No payment rows are invented. A missing payment record alone cannot establish whether the customer paid. |

## Future-dated order items

The project review flagged 15 rows in `shop.order_items` with future `updated_at` values. The original loader saved the largest timestamp it read. A timestamp ahead of the source clock could cause the next load to skip genuine changes made before that time.

The loader now captures the source transaction start time once per run. For each incremental table it caps the watermark at that time, preserves the original timestamps in staging and logs the number of future-dated rows when present. Those rows can be read again until the source clock catches up. Upserts by primary key prevent duplicate records.

On 21 December 2026 the first corrected load reread all five incremental tables to recover any missed changes. Staging held 3,651 order items with no duplicate IDs. The latest order item update was 13 December, earlier than the 21 December cutoff, so no rows were future-dated on that run. The next run read zero rows from all five incremental tables.

## Discounts and reconciliation

Treating a discount of 10 as 10% brought 1,025 of 1,028 eligible discounted orders within 0.01 of their recorded totals. This comparison required a usable order total and valid quantities, prices and discounts on every line.

| Order ID | Recorded total | Discounted lines | Difference | Successful payment |
| ---: | ---: | ---: | ---: | ---: |
| 200 | 51,750 | 50,250 | 1,500 | 51,750 |
| 800 | 70,975 | 69,475 | 1,500 | None recorded |
| 1000 | 75,000 | 73,500 | 1,500 | 75,000 |

Rounding by unit, line or order gave the same results for these three orders. The cause of each 1,500 difference remains unknown. The warehouse retains the gap in `int_order_summary.order_gap` for investigation and leaves it out of product revenue. Order 800 was cancelled.

**Revenue rule.** Merchandise revenue sums valid discounted lines on completed orders with no recorded refund. It can include completed orders without a payment record. Use the payment fact separately to analyse recorded collections.

## Validation

All 81 dbt data tests passed. The order item fact retained all 3,651 lines. Staging and the payment fact agreed on all 1,583 attempts, with 1,222 successful, 217 failed, 85 pending and 59 refunded. Neither contained duplicate payment IDs. An unchanged incremental rerun inserted zero payment rows.
