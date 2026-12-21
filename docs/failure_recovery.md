# Pipeline failure and recovery

## Warehouse lock timeout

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

## Failure during the second order item batch

Run the [mid-load integration test](../tests/test_mid_load.py) from the project root with the virtual environment active.

```bat
python tests\test_mid_load.py
```

The local warehouse role needs permission to create a database. The test connects to the local server using the warehouse settings, creates a uniquely named disposable database and removes it on exit. Both sides of the load use synthetic tables in that database. The remote source and the existing warehouse tables are untouched.

1. Load a baseline customer and order item. Save the full contents of all seven staging tables and five watermark records.
2. Change the customer and the original item, then add 500 more items. A check constraint in the disposable staging table rejects item 501.
3. Inspect the open transaction after batch one. It must show 500 changed items, the updated customer and the advanced customer watermark. Batch two must fail with PostgreSQL error `23514` on `reject_item_501`.
4. Reconnect after rollback. Compare every staging row and all watermark fields against the baseline, including the source cutoff and last success time.
5. Remove the test constraint and retry the same input. Check all 501 order items and the updated customer against their source rows. Verify both watermarks against the source timestamps and the cutoff.

The test reports the failed attempt and retry durations. A passing run prints `PASS rollback`, `PASS retry` and a final `OK`.

### Recorded mid-load test results

**Test date:** 21 December 2026

| Check | Result |
|---|---|
| Order items processed before failure | 500 |
| Customer watermark advanced before failure | Yes |
| Failure triggered on | Order item 501 |
| PostgreSQL SQLSTATE | 23514 |
| Time to failure | 0.836 seconds |
| Staging tables restored | 7 of 7 |
| Watermark records restored | 5 of 5 |
| Successful recovery time | 0.795 seconds |
| Order items verified after recovery | 501 |
| Total test duration | 13.041 seconds |
| Final result | PASS |

The test confirmed that a failure during the second batch rolled back all staging changes and watermark updates. After removing the deliberate constraint, the same input was processed successfully. The temporary database was removed after execution.
