# Recovery from a warehouse lock timeout

On 15 December 2026, a controlled test on the local PostgreSQL warehouse `retail_dw` blocked the staging pipeline at startup. The pipeline logged the failure and stopped. Once the lock was released, a manual rerun completed successfully.

## Recorded runs

Times are from the terminal output for `python src/main.py`.

| Run | Start | End | Elapsed | Outcome |
|---|---|---|---:|---|
| Watermark rows locked | 16:00:58.294 | 16:01:08.824 | 10.530 s | `OperationalError` with SQLSTATE `55P03` |
| Manual rerun | 16:01:38.085 | 16:01:44.132 | 6.047 s | `END retail staging load successful` |

The [pipeline](../src/main.py) requests a lock on the five rows in `etl.watermarks` before reading the source. A separate pgAdmin transaction held those rows longer than the pipeline's 10-second lock timeout. The failed run stopped before it could load staging data or advance a watermark.

## Recovery procedure

1. In the pgAdmin session holding the test lock, run `ROLLBACK;` to end the test transaction.
2. From the project root, run `python src/main.py` again.
3. Check `logs/pipeline.log` for the final status and rows loaded. Use [the staging validation query](../sql/validation_queries.sql) to check row counts, duplicate IDs and watermark values.

## What the rerun loaded

| Load type | Tables | Rows loaded |
|---|---|---:|
| Incremental | customers, addresses, orders, order_items, payments | 0 each |
| Full refresh | categories | 8 |
| Full refresh | products | 48 |

The five incremental tables had no rows newer than their saved watermarks. The zero counts describe rows processed during this run. Existing rows remained in staging.

This test demonstrates recovery from a lock conflict before extraction. A failure partway through a load would require a separate rollback test.
