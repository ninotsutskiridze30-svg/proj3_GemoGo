# GemoGo Project 3 — ETL Pipeline

Team: **Anano Kuchava, Tekla Kilasonia, Nino Tsutskiridze**

This repository contains the Project 3 SQL Server ETL pipeline, the Night 2 source-data changes, a guided test runner, verification queries, and the written report.

## Repository map

| Folder | File | Purpose |
|---|---|---|
| `source/` | `GemoGoDB_Night1_Setup.sql` | Creates and populates the source database from Appendix A. Run to reset `GemoGoDB` to Night 1. |
| `source/` | `GemoGoDB_Night2.sql` | Applies the app changes that happen after the Night 1 load. Run once between the two nights. |
| `ETL/` | `Tsutskiridze_Nino_GemoGoETL.sql` | Main, re-runnable build script. Recreates `GemoGoDW` from the Project 2 design, creates staging/log tables and all ETL procedures. It **does not run** the nightly pipeline. |
| `tests/` | `GemoGoDW_TestRunner.sql` | Runs either test phase and asserts expected checkpoints and rerun idempotency. |
| `tests/` | `GemoGoDW_TestQueries.sql` | Displays the detailed C1–C6 result sets for saving in the report. |
| `report/` | `Tsutskiridze_Nino_GemoGo_ETL.docx` | Project 3 explanations and verified Night 1/Night 2 test evidence. |

## Requirements

- SQL Server with `GO` batch support (for example, SSMS or `sqlcmd`).
- Permission to create/drop `GemoGoDB` and `GemoGoDW` for a clean test.
- Run all scripts against the same SQL Server instance. The ETL reads the source through three-part names and does not intentionally write to it.

> **Important:** `source/GemoGoDB_Night1_Setup.sql` drops and recreates `GemoGoDB`; the ETL build script drops and recreates `GemoGoDW`. Back up any database contents you need before running either script. Do not execute the Night 2 source changes more than once unless you reset `GemoGoDB` to its Appendix A state.

## First-time setup and test order

Use the following order. Run the scripts in SSMS, or use `sqlcmd` with the equivalent server/database connection options.

1. **Prepare the source.** Open `source/GemoGoDB_Night1_Setup.sql` and run the entire script. It recreates and populates `GemoGoDB` from Appendix A in the Night 1 state (30 orders).
2. **Build the warehouse and ETL.** Open `ETL/Tsutskiridze_Nino_GemoGoETL.sql` and run the entire script. It builds `GemoGoDW`; it does not call `etl.usp_RunNightly`.
3. **Test Night 1.** In `tests/GemoGoDW_TestRunner.sql`, set `@TestPhase = 1` near the top and execute the whole file. It runs the 2026-10-11 pipeline twice, checks the Night 1 totals, then checks that the second run made no dimension/fact inserts or updates.
4. **Inspect Night 1 results.** Run `tests/GemoGoDW_TestQueries.sql`. Save the output from C1–C6 for the report.
5. **Apply the app's next-day changes.** Run `source/GemoGoDB_Night2.sql` once. This updates orders 5028–5030, adds two ratings, updates customer/menu/courier data, and inserts customer 9 and orders 5031–5033.
6. **Test Night 2.** Set `@TestPhase = 2` in `tests/GemoGoDW_TestRunner.sql` and execute the whole file. It runs the 2026-10-12 pipeline twice, verifies the Night 2 checkpoints and idempotency, and checks that order 5028 was updated rather than duplicated.
7. **Capture final results.** Run `tests/GemoGoDW_TestQueries.sql` again. Include the final C1–C6 output, especially `etl.LoadLog` and `etl.RejectedRows`, in the report.

To repeat the full test, reset `GemoGoDB` to the Appendix A Night 1 state, rerun the ETL build script (which recreates `GemoGoDW`), then start again at step 3.

## What each ETL step does

The main SQL file is marked with `-- STEP 1` through `-- STEP 5` comments:

1. **Staging and extraction:** creates `stg` tables, `etl.LoadLog`, `etl.RejectedRows`, and `etl.usp_Extract`.
2. **Dimensions:** loads customer/courier Type 2 history and current Type 1 restaurant/menu attributes.
3. **Facts:** loads order lines and maintains the order-delivery accumulating snapshot; records data-quality decisions.
4. **Pipeline:** `etl.usp_RunNightly` runs extraction, dimensions, facts, and reconciliation checks in sequence. SQL Server Agent job examples are commented out.
5. **Testing:** test scripts exercise Night 1 and Night 2. The main ETL build script itself does not run either test night.

The Night 2 script intentionally changes source data. The test runner's phases are separate so you can inspect and save Night 1 results before applying those changes.

## Expected checkpoints

The runner asserts the standard Project 3 results (with order line `5023/3` rejected and order `5032`'s negative tip defaulted to zero):

| Check | After Night 1 | After Night 2 |
|---|---:|---:|
| `dim.Customer` rows (positive keys) | 11 | 13 |
| `dim.Courier` rows (positive keys) | 6 | 7 |
| `fact.OrderLine` rows | 47 | 52 |
| `fact.OrderDelivery` rows | 30 | 33 |
| Gross / discount / net | 963.00 / 15.00 / 948.00 | 1,060.00 / 18.40 / 1,041.60 |
| Delivery fees / tips | 125.00 / 29.50 | 137.50 / 30.50 |

Night 2 must show 28 delivered, 4 cancelled, and 1 placed order. Order 5028 must be delivered with `DeliveredDateKey = 20261010`, 41 minutes, and 5/5 stars. Any failed assertion raises a test error instead of silently reporting success.

## Rerun and source-safety notes

- Run Night 1 twice before making the Night 2 changes; the second run must report zero inserted/updated rows for every dimension and fact step.
- Run Night 2 twice; the second run must also report zero inserted/updated rows for those steps.
- `source/GemoGoDB_Night2.sql` is a one-time data-change script, **not** an idempotent reset script.
- The freshness/nightly SQL Agent examples are commented out and are not installed when the ETL build script is executed.
- The test runner assumes Appendix A has already created `GemoGoDB`; it never creates or resets the source database.

## Submission

The Word report includes the measured Night 1/Night 2 checkpoints, run logs, rejection decisions, and dimension history from the local SQL Server test run. Before enabling the commented SQL Agent jobs, configure Database Mail and create the `GemoGoDW Operator` operator with the group’s e-mail address.
