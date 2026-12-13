/*
    Guided Project 3 test runner

    Set @TestPhase to:
      1 = run Night 1 twice and assert Night 1 checkpoints/idempotency
      2 = after Night 1 has passed, run source/GemoGoDB_Night2.sql ONCE,
          then run Night 2 twice and assert Night 2 checkpoints/idempotency

    Execute the whole script in SSMS or sqlcmd. The source database is only
    read by this file's test calls; Phase 2 assumes its separate update script
    has already been run by the operator.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @TestPhase TINYINT = 1;
DECLARE @FirstRunLogID INT;
DECLARE @StepCount INT;
DECLARE @Rows INT;
DECLARE @Amount DECIMAL(18,2);
DECLARE @Gross DECIMAL(18,2);
DECLARE @Discount DECIMAL(18,2);
DECLARE @Net DECIMAL(18,2);
DECLARE @Fees DECIMAL(18,2);
DECLARE @Tips DECIMAL(18,2);

IF @TestPhase NOT IN (1, 2)
    THROW 51000, 'Set @TestPhase to 1 or 2 before running this test.', 1;

IF DB_ID(N'GemoGoDB') IS NULL OR DB_ID(N'GemoGoDW') IS NULL
    THROW 51001, 'Both GemoGoDB and GemoGoDW must exist before testing.', 1;

IF OBJECT_ID(N'GemoGoDW.etl.usp_RunNightly', N'P') IS NULL
   OR OBJECT_ID(N'GemoGoDW.etl.LoadLog', N'U') IS NULL
    THROW 51002, 'Run the ETL build script before running this test.', 1;

IF @TestPhase = 1
BEGIN
    IF (SELECT COUNT(*) FROM GemoGoDB.dbo.Orders) <> 30
        THROW 51003, 'Phase 1 requires GemoGoDB to be reset to Appendix A Night 1 (30 orders).', 1;

    EXEC GemoGoDW.etl.usp_RunNightly @LoadDate = '2026-10-11';
    SET @FirstRunLogID = (SELECT MAX(LogID) FROM GemoGoDW.etl.LoadLog);

    IF (SELECT COUNT(*) FROM GemoGoDW.etl.LoadLog
        WHERE LoadDate = '2026-10-11' AND StepName LIKE N'Extract.%'
          AND Status = N'Succeeded' AND RowsRead IS NOT NULL) <> 9
        THROW 51043, 'Night 1 extraction logging failed: expected one RowsRead log per source table.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.dim.Customer WHERE CustomerKey > 0;
    IF @Rows <> 11 THROW 51010, 'Night 1 checkpoint failed: expected 11 positive customer dimension rows.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.dim.Courier WHERE CourierKey > 0;
    IF @Rows <> 6 THROW 51011, 'Night 1 checkpoint failed: expected 6 positive courier dimension rows.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.fact.OrderLine;
    IF @Rows <> 47 THROW 51012, 'Night 1 checkpoint failed: expected 47 order lines when rejecting 5023/3.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.fact.OrderDelivery;
    IF @Rows <> 30 THROW 51013, 'Night 1 checkpoint failed: expected 30 order-delivery rows.', 1;

    SELECT @Gross = SUM(GrossAmount),
           @Discount = SUM(DiscountAmount),
           @Net = SUM(NetAmount)
    FROM GemoGoDW.fact.OrderLine;
    IF @Gross <> 963.00 OR @Discount <> 15.00 OR @Net <> 948.00
        THROW 51014, 'Night 1 checkpoint failed: order-line money totals differ from the expected values.', 1;

    SELECT @Fees = SUM(DeliveryFee), @Tips = SUM(TipAmount)
    FROM GemoGoDW.fact.OrderDelivery;
    IF @Fees <> 125.00 OR @Tips <> 29.50
        THROW 51015, 'Night 1 checkpoint failed: delivery fee or tip totals differ from expected.', 1;

    IF (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Delivered') <> 24
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Cancelled') <> 3
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'PickedUp') <> 1
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Accepted') <> 1
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Placed') <> 1
        THROW 51042, 'Night 1 checkpoint failed: order status counts differ from expected.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11'
          AND SourceTable = N'OrderItems'
          AND SourceKey = N'5023/3'
          AND Action = N'Rejected'
    )
        THROW 51016, 'Night 1 data-quality check failed: rejected order line 5023/3 was not logged.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11'
          AND SourceTable = N'Ratings'
          AND SourceKey = N'5019'
          AND Action = N'Defaulted'
    )
       OR NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5019 AND RestaurantStars IS NULL
    )
        THROW 51018, 'Night 1 data-quality check failed: invalid rating on order 5019 was not defaulted to NULL and logged.', 1;

    IF NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Customers'
          AND SourceKey = N'8' AND Action = N'Flagged'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Customers'
          AND SourceKey = N'2' AND Reason LIKE N'Phone format%'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Customers'
          AND SourceKey = N'3' AND Reason LIKE N'Phone format%'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Customers'
          AND SourceKey = N'3' AND Reason LIKE N'Email is NULL%'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'MenuItems'
          AND SourceKey = N'10' AND Action = N'Fixed'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Orders'
          AND SourceKey = N'5026' AND Action = N'Flagged'
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-11' AND SourceTable = N'Orders'
          AND SourceKey = N'5027' AND Action = N'Flagged'
    )
        THROW 51019, 'Night 1 data-quality check failed: menu category fix or suspicious orders 5026/5027 were not logged.', 1;

    IF NOT EXISTS (
        SELECT 1 FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5026 AND DeliveredDateKey = -1 AND MinutesToDeliver IS NULL AND IsSuspicious = 1
    ) OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5027 AND MinutesToPickUp IS NULL AND IsSuspicious = 1
    )
        THROW 51041, 'Night 1 data-quality check failed: missing or impossible delivery timestamps were not represented correctly.', 1;

    EXEC GemoGoDW.etl.usp_RunNightly @LoadDate = '2026-10-11';

    SELECT @StepCount = COUNT(*)
    FROM GemoGoDW.etl.LoadLog
    WHERE LogID > @FirstRunLogID
      AND LoadDate = '2026-10-11'
      AND StepName IN
          (N'dim.Customer', N'dim.Courier', N'dim.Restaurant', N'dim.MenuItem',
           N'fact.OrderLine', N'fact.OrderDelivery')
      AND Status = N'Succeeded'
      AND ISNULL(RowsInserted, -1) = 0
      AND ISNULL(RowsUpdated, -1) = 0;

    IF @StepCount <> 6
        THROW 51017, 'Night 1 idempotency check failed: expected six successful dimension/fact steps with zero inserts and updates on rerun.', 1;

    PRINT 'PASS: Night 1 checkpoints and rerun idempotency.';
END;

IF @TestPhase = 2
BEGIN
    IF (SELECT COUNT(*) FROM GemoGoDB.dbo.Orders) <> 33
       OR NOT EXISTS (SELECT 1 FROM GemoGoDB.dbo.Orders WHERE OrderID = 5033)
        THROW 51020, 'Phase 2 requires GemoGoDB_Night2.sql to have been run once after Night 1.', 1;

    IF (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery) <> 30
        THROW 51021, 'Phase 2 requires a successfully loaded Night 1 warehouse (30 orders) before Night 2.', 1;

    EXEC GemoGoDW.etl.usp_RunNightly @LoadDate = '2026-10-12';
    SET @FirstRunLogID = (SELECT MAX(LogID) FROM GemoGoDW.etl.LoadLog);

    IF (SELECT COUNT(*) FROM GemoGoDW.etl.LoadLog
        WHERE LoadDate = '2026-10-12' AND StepName LIKE N'Extract.%'
          AND Status = N'Succeeded' AND RowsRead IS NOT NULL) <> 9
        THROW 51044, 'Night 2 extraction logging failed: expected one RowsRead log per source table.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.dim.Customer WHERE CustomerKey > 0;
    IF @Rows <> 13 THROW 51030, 'Night 2 checkpoint failed: expected 13 positive customer dimension rows.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.dim.Courier WHERE CourierKey > 0;
    IF @Rows <> 7 THROW 51031, 'Night 2 checkpoint failed: expected 7 positive courier dimension rows.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.fact.OrderLine;
    IF @Rows <> 52 THROW 51032, 'Night 2 checkpoint failed: expected 52 order lines when rejecting 5023/3.', 1;

    SELECT @Rows = COUNT(*) FROM GemoGoDW.fact.OrderDelivery;
    IF @Rows <> 33 THROW 51033, 'Night 2 checkpoint failed: expected 33 order-delivery rows.', 1;

    SELECT @Gross = SUM(GrossAmount),
           @Discount = SUM(DiscountAmount),
           @Net = SUM(NetAmount)
    FROM GemoGoDW.fact.OrderLine;
    IF @Gross <> 1060.00 OR @Discount <> 18.40 OR @Net <> 1041.60
        THROW 51034, 'Night 2 checkpoint failed: order-line money totals differ from expected.', 1;

    SELECT @Fees = SUM(DeliveryFee), @Tips = SUM(TipAmount)
    FROM GemoGoDW.fact.OrderDelivery;
    IF @Fees <> 137.50 OR @Tips <> 30.50
        THROW 51035, 'Night 2 checkpoint failed: delivery fees/tips differ from expected (5032 tip defaulted to zero).', 1;

    IF (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Delivered') <> 28
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Cancelled') <> 4
       OR (SELECT COUNT(*) FROM GemoGoDW.fact.OrderDelivery WHERE OrderStatus = N'Placed') <> 1
        THROW 51036, 'Night 2 checkpoint failed: order status counts differ from expected.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5028
          AND OrderStatus = N'Delivered'
          AND DeliveredDateKey = 20261010
          AND MinutesToDeliver = 41
          AND RestaurantStars = 5
          AND CourierStars = 5
    )
        THROW 51037, 'Night 2 checkpoint failed: order 5028 was not updated to its delivered/rated state.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5030
          AND OrderStatus = N'Cancelled'
          AND AcceptedDateKey = 20261011
          AND CancelledDateKey = 20261011
          AND CourierKey = (
              SELECT CourierKey
              FROM GemoGoDW.dim.Courier
              WHERE CourierID = 2
                AND CAST('2026-10-10' AS DATE) BETWEEN ValidFrom AND ValidTo
          )
    )
        THROW 51038, 'Night 2 checkpoint failed: order 5030 status, dates, or courier key is incorrect.', 1;

    IF NOT EXISTS (
        SELECT 1
        FROM GemoGoDW.etl.RejectedRows
        WHERE LoadDate = '2026-10-12'
          AND SourceTable = N'Orders'
          AND SourceKey = N'5032'
          AND Action = N'Defaulted'
    )
       OR NOT EXISTS (
        SELECT 1 FROM GemoGoDW.fact.OrderDelivery
        WHERE OrderID = 5032 AND TipAmount = 0
    )
        THROW 51039, 'Night 2 data-quality check failed: negative tip on 5032 was not defaulted and logged.', 1;

    EXEC GemoGoDW.etl.usp_RunNightly @LoadDate = '2026-10-12';

    SELECT @StepCount = COUNT(*)
    FROM GemoGoDW.etl.LoadLog
    WHERE LogID > @FirstRunLogID
      AND LoadDate = '2026-10-12'
      AND StepName IN
          (N'dim.Customer', N'dim.Courier', N'dim.Restaurant', N'dim.MenuItem',
           N'fact.OrderLine', N'fact.OrderDelivery')
      AND Status = N'Succeeded'
      AND ISNULL(RowsInserted, -1) = 0
      AND ISNULL(RowsUpdated, -1) = 0;

    IF @StepCount <> 6
        THROW 51040, 'Night 2 idempotency check failed: expected six successful dimension/fact steps with zero inserts and updates on rerun.', 1;

    PRINT 'PASS: Night 2 checkpoints and rerun idempotency.';
END;
GO
