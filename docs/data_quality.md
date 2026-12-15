# Data Quality Report

## 1. Overview

The source database was explored using Python and PostgreSQL to identify inconsistencies, missing values duplicate records and invalid numerical values before loading the data into the warehouse.

## 2. Source Data Summary

| Table | Record Count |
| Customers | 310 |
| Categories | 8 |
| Addresses | 465 |
| Products | 48 |
| Orders | 1,500 |
| Order Items | 3,651 |
| Payments | 1,583 |
| Total | 7,565 |

## 3. Identified Data Quality Issues

| Issue         | Count         | Proposed Solution |
| Missing emails | 15 | Convert empty values to NULL |
| Missing phone numbers | 12 | Standardize missing values to NULL |
| Duplicate email groups | 10 | Normalize emails and investigate duplicates |
| Orders with multiple payments | 99 | Investigate payment retries and retain valid attempts |
| Invalid quantities | 5 | Flag affected records for validation |
| Negative order totals | 1 | Investigate possible refunds or data entry errors |

## 4. Payment Status Distribution

| Status | Count |
|---|---:|
| Successful | 1,222 |
| Failed | 217 |
| Pending | 85 |
| Refunded | 59 |
| Total | 1,583 |

Successful payments accounted for approximately 77.20% of all payment records.

## 5. Data Cleaning Strategy

The original source data will be preserved in the staging layer. Cleaning and standardization will be performed using dbt staging models before building the analytics tables.

Records with questionable numerical values will be flagged for investigation. Customer records will be identified using customer IDs rather than email addresses alone.

## 6. Tools Used

- Python
- PostgreSQL
- Supabase
- Psycopg2
- SQL

## 7. Validation Script

The data quality checks can be reproduced by running:

    python src/data_quality.py