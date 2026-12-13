-- Group members:
-- Tekla Kilasonia
-- Anano Kuchava
-- Nino Tsutskiridze

-- PROJECT 2 — GemoGoDW
-- STEP 4
-- Filtered indexes (UX_Customer_Current, UX_Courier_Current) need these options.
-- SSMS sets them by default, sqlcmd does not; setting them here makes the script run in any client.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
USE master;
GO
IF DB_ID('GemoGoDW') IS NOT NULL
BEGIN
    ALTER DATABASE GemoGoDW SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE GemoGoDW;
END;
GO
CREATE DATABASE GemoGoDW;
GO
USE GemoGoDW;
GO
CREATE SCHEMA dim;
GO
CREATE SCHEMA fact;
GO

-- dim.Date: exactly the columns of Lecture N6
CREATE TABLE dim.[Date] (
    DateKey     INT          NOT NULL CONSTRAINT PK_Date PRIMARY KEY, -- yyyymmdd
    FullDate    DATE         NULL,     -- NULL only in the -1 / -2 rows
    [Year]      SMALLINT     NOT NULL,
    Quarter     TINYINT      NOT NULL,
    [Month]     TINYINT      NOT NULL,
    MonthName   NVARCHAR(20) NOT NULL,
    DayOfWeek   NVARCHAR(20) NOT NULL,
    IsWeekend   BIT          NOT NULL,
    IsHoliday   BIT          NOT NULL,
    HolidayName NVARCHAR(50) NULL
);

-- Special rows: -1 = Unknown / not yet, -2 = Not applicable (see design 2c)
INSERT dim.[Date] (DateKey, FullDate, [Year], Quarter, [Month], MonthName,
                   DayOfWeek, IsWeekend, IsHoliday, HolidayName)
VALUES (-1, NULL, 0, 0, 0, N'Unknown',        N'Unknown',        0, 0, N'Unknown'),
       (-2, NULL, 0, 0, 0, N'Not applicable', N'Not applicable', 0, 0, N'Not applicable');

-- 1095 days, 2025-01-01 .. 2027-12-31, one set-based insert
WITH n AS (
    SELECT TOP (1095) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
    FROM   sys.all_objects AS a CROSS JOIN sys.all_objects AS b
), d AS (
    SELECT DATEADD(DAY, i, CAST('20250101' AS DATE)) AS FullDate,
           DATEDIFF(DAY, '19000101', DATEADD(DAY, i, CAST('20250101' AS DATE))) % 7 AS Dow -- 0 = Monday
    FROM   n
)
INSERT dim.[Date] (DateKey, FullDate, [Year], Quarter, [Month], MonthName,
                   DayOfWeek, IsWeekend, IsHoliday, HolidayName)
SELECT CONVERT(INT, CONVERT(CHAR(8), FullDate, 112)),
       FullDate,
       YEAR(FullDate),
       DATEPART(QUARTER, FullDate),
       MONTH(FullDate),
       CHOOSE(MONTH(FullDate), N'January', N'February', N'March', N'April', N'May', N'June',
              N'July', N'August', N'September', N'October', N'November', N'December'),
       CHOOSE(Dow + 1, N'Monday', N'Tuesday', N'Wednesday', N'Thursday',
              N'Friday', N'Saturday', N'Sunday'),
       CASE WHEN Dow IN (5, 6) THEN 1 ELSE 0 END,
       0,
       NULL
FROM d;

-- Public holidays of Georgia, 2026 (other years stay 0)
UPDATE dt
SET    dt.IsHoliday = 1, dt.HolidayName = h.HolidayName
FROM   dim.[Date] AS dt
JOIN  (VALUES ('20260101', N'New Year'), ('20260102', N'New Year'),
              ('20260107', N'Orthodox Christmas'), ('20260119', N'Epiphany'),
              ('20260303', N'Mother''s Day'), ('20260308', N'International Women''s Day'),
              ('20260409', N'National Unity Day'), ('20260410', N'Good Friday'),
              ('20260411', N'Holy Saturday'), ('20260412', N'Orthodox Easter Sunday'),
              ('20260413', N'Easter Monday'), ('20260509', N'Victory Day'),
              ('20260512', N'St Andrew''s Day'), ('20260517', N'Family Sanctity Day'),
              ('20260526', N'Independence Day'), ('20260828', N'Mariamoba (St Mary''s Day)'),
              ('20261014', N'Svetitskhovloba'), ('20261123', N'Giorgoba (St George''s Day)')
      ) AS h (HDate, HolidayName)
  ON   dt.FullDate = CAST(h.HDate AS DATE);
GO
CREATE TABLE dim.OrderFlags (
    OrderFlagsKey INT          NOT NULL CONSTRAINT PK_OrderFlags PRIMARY KEY,
    PaymentMethod NVARCHAR(10) NOT NULL,   -- Card / Cash
    HasPromo      NVARCHAR(10) NOT NULL,   -- Yes / No
    IsScheduled   NVARCHAR(10) NOT NULL,   -- Yes / No
    CONSTRAINT UQ_OrderFlags UNIQUE (PaymentMethod, HasPromo, IsScheduled)
);
INSERT dim.OrderFlags (OrderFlagsKey, PaymentMethod, HasPromo, IsScheduled)
VALUES (-1, N'Unknown', N'Unknown', N'Unknown');

INSERT dim.OrderFlags (OrderFlagsKey, PaymentMethod, HasPromo, IsScheduled)
SELECT ROW_NUMBER() OVER (ORDER BY p.v, h.v, s.v), p.v, h.v, s.v
FROM        (VALUES (N'Card'), (N'Cash')) AS p (v)
CROSS JOIN  (VALUES (N'No'),   (N'Yes'))  AS h (v)
CROSS JOIN  (VALUES (N'No'),   (N'Yes'))  AS s (v);   -- 8 rows, keys 1..8
GO
CREATE TABLE dim.Customer (
    CustomerKey    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Customer PRIMARY KEY,
    CustomerID     INT           NOT NULL,   -- business key
    FullName       NVARCHAR(100) NOT NULL,   -- type 1
    City           NVARCHAR(50)  NOT NULL,   -- type 2
    Region         NVARCHAR(50)  NOT NULL,   -- type 2
    Segment        NVARCHAR(10)  NOT NULL,   -- type 2: Regular / VIP
    RegisteredDate DATE          NOT NULL,   -- type 0
    ValidFrom      DATE          NOT NULL,
    ValidTo        DATE          NOT NULL CONSTRAINT DF_Customer_ValidTo   DEFAULT '99991231',
    IsCurrent      BIT           NOT NULL CONSTRAINT DF_Customer_IsCurrent DEFAULT 1
);
CREATE UNIQUE INDEX UX_Customer_Current ON dim.Customer (CustomerID) WHERE IsCurrent = 1;

SET IDENTITY_INSERT dim.Customer ON;
INSERT dim.Customer (CustomerKey, CustomerID, FullName, City, Region, Segment,
                     RegisteredDate, ValidFrom, ValidTo, IsCurrent)
VALUES (-1, -1, N'Unknown', N'Unknown', N'Unknown', N'Unknown',
        '19000101', '19000101', '99991231', 1);
SET IDENTITY_INSERT dim.Customer OFF;
-- Start generated surrogate keys at 1 so the assignment's positive-key checkpoint includes every member.
DBCC CHECKIDENT ('dim.Customer', RESEED, 1);
GO

CREATE TABLE dim.Courier (
    CourierKey  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Courier PRIMARY KEY,
    CourierID   INT           NOT NULL,      -- business key
    FullName    NVARCHAR(100) NOT NULL,      -- type 1
    VehicleType NVARCHAR(20)  NOT NULL,      -- type 2: Bike / Scooter / Car
    City        NVARCHAR(50)  NOT NULL,      -- type 2
    Region      NVARCHAR(50)  NOT NULL,      -- type 2
    HiredDate   DATE          NOT NULL,      -- type 0
    ValidFrom   DATE          NOT NULL,
    ValidTo     DATE          NOT NULL CONSTRAINT DF_Courier_ValidTo   DEFAULT '99991231',
    IsCurrent   BIT           NOT NULL CONSTRAINT DF_Courier_IsCurrent DEFAULT 1
);
CREATE UNIQUE INDEX UX_Courier_Current ON dim.Courier (CourierID) WHERE IsCurrent = 1;

SET IDENTITY_INSERT dim.Courier ON;
INSERT dim.Courier (CourierKey, CourierID, FullName, VehicleType, City, Region,
                    HiredDate, ValidFrom, ValidTo, IsCurrent)
VALUES (-1, -1, N'Unknown',        N'Unknown',        N'Unknown',        N'Unknown',
        '19000101', '19000101', '99991231', 1),
       (-2, -2, N'Not applicable', N'Not applicable', N'Not applicable', N'Not applicable',
        '19000101', '19000101', '99991231', 1);   -- order cancelled before a courier
SET IDENTITY_INSERT dim.Courier OFF;
DBCC CHECKIDENT ('dim.Courier', RESEED, 1);
GO
CREATE TABLE dim.Restaurant (
    RestaurantKey         INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Restaurant PRIMARY KEY,
    RestaurantID          INT           NOT NULL CONSTRAINT UQ_Restaurant_RestaurantID UNIQUE,
    RestaurantName        NVARCHAR(100) NOT NULL,   -- type 1
    CuisineType           NVARCHAR(30)  NOT NULL,   -- type 1, cleaned
    City                  NVARCHAR(50)  NOT NULL,   -- type 1
    Region                NVARCHAR(50)  NOT NULL,   -- type 1
    CurrentCommissionRate DECIMAL(4,3)  NOT NULL,   -- type 1, information only
    IsActive              BIT           NOT NULL,   -- type 1
    JoinedDate            DATE          NOT NULL    -- type 0
);
SET IDENTITY_INSERT dim.Restaurant ON;
INSERT dim.Restaurant (RestaurantKey, RestaurantID, RestaurantName, CuisineType,
                       City, Region, CurrentCommissionRate, IsActive, JoinedDate)
VALUES (-1, -1, N'Unknown', N'Unknown', N'Unknown', N'Unknown', 0, 0, '19000101');
SET IDENTITY_INSERT dim.Restaurant OFF;
DBCC CHECKIDENT ('dim.Restaurant', RESEED, 1);
GO

CREATE TABLE dim.MenuItem (
    MenuItemKey  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_MenuItem PRIMARY KEY,
    MenuItemID   INT           NOT NULL CONSTRAINT UQ_MenuItem_MenuItemID UNIQUE,
    MenuItemName NVARCHAR(100) NOT NULL,   -- type 1
    Category     NVARCHAR(30)  NOT NULL,   -- type 1, cleaned
    IsAvailable  BIT           NOT NULL    -- type 1
);
SET IDENTITY_INSERT dim.MenuItem ON;
INSERT dim.MenuItem (MenuItemKey, MenuItemID, MenuItemName, Category, IsAvailable)
VALUES (-1, -1, N'Unknown', N'Unknown', 0);
SET IDENTITY_INSERT dim.MenuItem OFF;
DBCC CHECKIDENT ('dim.MenuItem', RESEED, 1);
GO
CREATE TABLE fact.OrderLine (
    OrderDateKey     INT NOT NULL CONSTRAINT FK_OrderLine_OrderDate  REFERENCES dim.[Date] (DateKey),
    CustomerKey      INT NOT NULL CONSTRAINT FK_OrderLine_Customer   REFERENCES dim.Customer (CustomerKey),
    RestaurantKey    INT NOT NULL CONSTRAINT FK_OrderLine_Restaurant REFERENCES dim.Restaurant (RestaurantKey),
    MenuItemKey      INT NOT NULL CONSTRAINT FK_OrderLine_MenuItem   REFERENCES dim.MenuItem (MenuItemKey),
    OrderFlagsKey    INT NOT NULL CONSTRAINT FK_OrderLine_OrderFlags REFERENCES dim.OrderFlags (OrderFlagsKey),
    OrderID          INT     NOT NULL,          -- degenerate
    LineNumber       TINYINT NOT NULL,          -- degenerate
    Quantity         INT           NOT NULL CONSTRAINT CK_OrderLine_Quantity CHECK (Quantity > 0),
    GrossAmount      DECIMAL(10,2) NOT NULL,    -- Quantity * UnitPrice
    DiscountAmount   DECIMAL(10,2) NOT NULL,
    NetAmount        DECIMAL(10,2) NOT NULL,    -- Gross - Discount
    CommissionAmount DECIMAL(10,2) NOT NULL,    -- Net * rate valid on the order date
    CONSTRAINT PK_OrderLine PRIMARY KEY (OrderID, LineNumber)
);

CREATE TABLE fact.OrderDelivery (
    PlacedDateKey    INT NOT NULL CONSTRAINT FK_OrderDelivery_PlacedDate    REFERENCES dim.[Date] (DateKey),
    AcceptedDateKey  INT NOT NULL CONSTRAINT FK_OrderDelivery_AcceptedDate  REFERENCES dim.[Date] (DateKey),
    PickedUpDateKey  INT NOT NULL CONSTRAINT FK_OrderDelivery_PickedUpDate  REFERENCES dim.[Date] (DateKey),
    DeliveredDateKey INT NOT NULL CONSTRAINT FK_OrderDelivery_DeliveredDate REFERENCES dim.[Date] (DateKey),
    CancelledDateKey INT NOT NULL CONSTRAINT FK_OrderDelivery_CancelledDate REFERENCES dim.[Date] (DateKey),
    CustomerKey      INT NOT NULL CONSTRAINT FK_OrderDelivery_Customer      REFERENCES dim.Customer (CustomerKey),
    RestaurantKey    INT NOT NULL CONSTRAINT FK_OrderDelivery_Restaurant    REFERENCES dim.Restaurant (RestaurantKey),
    CourierKey       INT NOT NULL CONSTRAINT FK_OrderDelivery_Courier       REFERENCES dim.Courier (CourierKey),
    OrderFlagsKey    INT NOT NULL CONSTRAINT FK_OrderDelivery_OrderFlags    REFERENCES dim.OrderFlags (OrderFlagsKey),
    OrderID          INT          NOT NULL CONSTRAINT PK_OrderDelivery PRIMARY KEY,  -- degenerate
    OrderStatus      NVARCHAR(12) NOT NULL,     -- degenerate
    PromoCode        NVARCHAR(20) NULL,         -- degenerate; NULL = no promo
    ItemCount        INT           NOT NULL,
    FoodAmount       DECIMAL(10,2) NOT NULL,    -- SUM(NetAmount) of the lines
    DeliveryFee      DECIMAL(10,2) NOT NULL,
    TipAmount        DECIMAL(10,2) NOT NULL,
    MinutesToAccept  INT NULL,                  -- NULL until accepted
    MinutesToPickUp  INT NULL,                  -- NULL until picked up
    MinutesToDeliver INT NULL,                  -- Placed -> Delivered; NULL until delivered
    RestaurantStars  TINYINT NULL CONSTRAINT CK_OrderDelivery_RestStars    CHECK (RestaurantStars BETWEEN 1 AND 5),
    CourierStars     TINYINT NULL CONSTRAINT CK_OrderDelivery_CourierStars CHECK (CourierStars    BETWEEN 1 AND 5),
    IsSuspicious     BIT NOT NULL CONSTRAINT DF_OrderDelivery_IsSuspicious DEFAULT 0
);
GO

-- Sanity checks of the filled tables
SELECT COUNT(*) AS DateRows    FROM dim.[Date];      -- 1097 (1095 + -1 + -2)
SELECT COUNT(*) AS HolidayRows FROM dim.[Date] WHERE IsHoliday = 1;   -- 18
SELECT * FROM dim.OrderFlags ORDER BY OrderFlagsKey;  -- 9 rows (-1, 1..8)

GO

-- STEP 5: QUERIES

-- Q3: Food sales by customer segment (Regular / VIP) as it was on the order date.
-- History: AS IT WAS. Joining on CustomerKey gives the version valid on the order date,
-- so Nino's January order counts as Regular even though she is VIP today.
-- fact.OrderLine holds the lines of every order (its grain); only delivered orders are sales,
-- and the status lives in fact.OrderDelivery, so we join the two facts on the degenerate OrderID.
SELECT c.Segment,
       SUM(f.NetAmount) AS FoodSales
FROM   fact.OrderLine     AS f
JOIN   fact.OrderDelivery AS od ON od.OrderID    = f.OrderID
JOIN   dim.Customer       AS c  ON c.CustomerKey = f.CustomerKey
WHERE  od.OrderStatus = N'Delivered'
GROUP BY c.Segment
ORDER BY c.Segment;

-- Q4: Average delivery time in minutes (placed -> delivered) by city and courier vehicle type.
-- History: AS IT WAS. CourierKey points to the version valid on the order date,
-- so Saba's deliveries before 1 June count as Bike. City = the courier's city in that same version (type 2).
SELECT co.City,
       co.VehicleType,
       COUNT(*)                                       AS DeliveredOrders,
       CAST(AVG(CAST(f.MinutesToDeliver AS DECIMAL(12,2))) AS DECIMAL(10,1)) AS AvgMinutesToDeliver
FROM   fact.OrderDelivery AS f
JOIN   dim.Courier        AS co ON co.CourierKey = f.CourierKey
WHERE  f.OrderStatus = N'Delivered'
  AND  f.MinutesToDeliver IS NOT NULL      -- only orders with a real delivery time (excludes 5026)
  AND  f.IsSuspicious = 0                  -- 5027: delivered before pickup, its 15 minutes are not reliable
GROUP BY co.City, co.VehicleType
ORDER BY co.City, co.VehicleType;

-- Q6: Number of orders and delivery fees on weekends, on public holidays and on other days.
-- History: AS IT IS NOW. Only calendar attributes of dim.Date (role = Placed date), which never change.
-- A holiday that falls on a weekend counts as a holiday (e.g. Easter Sunday, 12 April).
-- Fees count only for delivered orders: a cancelled order earned no fee (Step 1, finding 8).
SELECT CASE WHEN d.IsHoliday = 1 THEN N'Public holiday'
            WHEN d.IsWeekend = 1 THEN N'Weekend'
            ELSE N'Other day' END                    AS DayType,
       COUNT(*)                                      AS Orders,
       SUM(CASE WHEN f.OrderStatus = N'Delivered'
                THEN f.DeliveryFee ELSE 0 END)       AS DeliveryFees
FROM   fact.OrderDelivery AS f
JOIN   dim.[Date]         AS d ON d.DateKey = f.PlacedDateKey
GROUP BY CASE WHEN d.IsHoliday = 1 THEN N'Public holiday'
              WHEN d.IsWeekend = 1 THEN N'Weekend'
              ELSE N'Other day' END;

-- Q8: Cancelled orders by stage: before or after the restaurant accepted.
-- History: AS IT IS NOW (no dimension history: the stage is stored in the fact). The date keys tell the stage: CancelledDateKey > 0 means cancelled;
-- AcceptedDateKey = -2 means it was never accepted (cancelled before), a real key means after.
SELECT CASE WHEN f.AcceptedDateKey > 0 THEN N'After acceptance'
            WHEN f.AcceptedDateKey = -2 THEN N'Before acceptance'
            ELSE N'Unknown stage' END AS CancelStage,
       COUNT(*)                           AS CancelledOrders,
       SUM(f.FoodAmount)                  AS LostFoodAmount
FROM   fact.OrderDelivery AS f
WHERE  f.CancelledDateKey > 0
GROUP BY CASE WHEN f.AcceptedDateKey > 0 THEN N'After acceptance'
              WHEN f.AcceptedDateKey = -2 THEN N'Before acceptance'
            ELSE N'Unknown stage' END;

-- Q9: Number of distinct customers who ordered, per month and per customer city as it was.
-- History: AS IT WAS (join on CustomerKey). Count CustomerID, not CustomerKey,
-- or a customer with two versions in one month would be counted twice (N7).
SELECT d.[Year],
       d.[Month],
       d.MonthName,
       c.City,
       COUNT(DISTINCT c.CustomerID) AS Customers
FROM   fact.OrderDelivery AS f
JOIN   dim.Customer       AS c ON c.CustomerKey = f.CustomerKey
JOIN   dim.[Date]         AS d ON d.DateKey     = f.PlacedDateKey
GROUP BY d.[Year], d.[Month], d.MonthName, c.City
ORDER BY d.[Year], d.[Month], c.City;
GO

-- =====================================================================
-- STEP 1 - STAGING AND EXTRACTION
-- =====================================================================

-- Team:
-- Anano Kuchava
-- Tekla Kilasonia
-- Nino Tsutskiridze

CREATE SCHEMA stg;
GO
CREATE SCHEMA etl;
GO

CREATE TABLE etl.LoadLog (
    LogID        INT IDENTITY(1,1) PRIMARY KEY,
    LoadDate     DATE           NOT NULL,
    StepName     NVARCHAR(50)   NOT NULL,
    StartedAt    DATETIME2(0)   NOT NULL DEFAULT SYSDATETIME(),
    FinishedAt   DATETIME2(0)   NULL,
    Status       NVARCHAR(10)   NOT NULL,
    RowsRead     INT            NULL,
    RowsInserted INT            NULL,
    RowsUpdated  INT            NULL,
    RowsRejected INT            NULL,
    ErrorMessage NVARCHAR(4000) NULL
);

CREATE TABLE etl.RejectedRows (
    RejectID    INT IDENTITY(1,1) PRIMARY KEY,
    LoadDate    DATE          NOT NULL,
    SourceTable SYSNAME       NOT NULL,
    SourceKey   NVARCHAR(50)  NOT NULL,
    Reason      NVARCHAR(200) NOT NULL,
    Action      NVARCHAR(10)  NOT NULL
        CHECK (Action IN (N'Rejected', N'Fixed', N'Defaulted', N'Flagged')),
    LoggedAt    DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
GO

CREATE TABLE stg.Cities (
    LoadDate DATE NOT NULL,
    CityID INT NULL,
    Name NVARCHAR(50) NULL,
    Region NVARCHAR(50) NULL
);

CREATE TABLE stg.Customers (
    LoadDate DATE NOT NULL,
    CustomerID INT NULL,
    FullName NVARCHAR(100) NULL,
    Email NVARCHAR(100) NULL,
    Phone NVARCHAR(30) NULL,
    CityID INT NULL,
    Segment NVARCHAR(10) NULL,
    RegisteredAt DATETIME2(0) NULL
);

CREATE TABLE stg.Restaurants (
    LoadDate DATE NOT NULL,
    RestaurantID INT NULL,
    Name NVARCHAR(100) NULL,
    CuisineType NVARCHAR(30) NULL,
    CityID INT NULL,
    CommissionRate DECIMAL(4,3) NULL,
    JoinedAt DATE NULL,
    IsActive BIT NULL
);

CREATE TABLE stg.MenuItems (
    LoadDate DATE NOT NULL,
    MenuItemID INT NULL,
    RestaurantID INT NULL,
    Name NVARCHAR(100) NULL,
    Category NVARCHAR(30) NULL,
    Price DECIMAL(8,2) NULL,
    IsAvailable BIT NULL
);

CREATE TABLE stg.Couriers (
    LoadDate DATE NOT NULL,
    CourierID INT NULL,
    FullName NVARCHAR(100) NULL,
    VehicleType NVARCHAR(10) NULL,
    CityID INT NULL,
    HiredAt DATE NULL
);

CREATE TABLE stg.Orders (
    LoadDate DATE NOT NULL,
    OrderID INT NULL,
    CustomerID INT NULL,
    RestaurantID INT NULL,
    CourierID INT NULL,
    Status NVARCHAR(12) NULL,
    PlacedAt DATETIME2(0) NULL,
    AcceptedAt DATETIME2(0) NULL,
    PickedUpAt DATETIME2(0) NULL,
    DeliveredAt DATETIME2(0) NULL,
    CancelledAt DATETIME2(0) NULL,
    PaymentMethod NVARCHAR(10) NULL,
    PromoCode NVARCHAR(20) NULL,
    IsScheduled BIT NULL,
    DeliveryFee DECIMAL(6,2) NULL,
    TipAmount DECIMAL(6,2) NULL
);

CREATE TABLE stg.OrderItems (
    LoadDate DATE NOT NULL,
    OrderID INT NULL,
    LineNumber TINYINT NULL,
    MenuItemID INT NULL,
    Quantity INT NULL,
    UnitPrice DECIMAL(8,2) NULL,
    DiscountAmount DECIMAL(8,2) NULL
);

CREATE TABLE stg.Ratings (
    LoadDate DATE NOT NULL,
    OrderID INT NULL,
    RestaurantStars TINYINT NULL,
    CourierStars TINYINT NULL,
    RatedAt DATETIME2(0) NULL
);

CREATE TABLE stg.ChangeLog (
    LoadDate DATE NOT NULL,
    ChangeID INT NULL,
    TableName SYSNAME NULL,
    RecordID INT NULL,
    ColumnName SYSNAME NULL,
    OldValue NVARCHAR(100) NULL,
    NewValue NVARCHAR(100) NULL,
    ChangedAt DATETIME2(0) NULL
);
GO

CREATE OR ALTER PROCEDURE etl.usp_Extract
    @LoadDate DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    TRUNCATE TABLE stg.Cities;
    TRUNCATE TABLE stg.Customers;
    TRUNCATE TABLE stg.Restaurants;
    TRUNCATE TABLE stg.MenuItems;
    TRUNCATE TABLE stg.Couriers;
    TRUNCATE TABLE stg.Orders;
    TRUNCATE TABLE stg.OrderItems;
    TRUNCATE TABLE stg.Ratings;
    TRUNCATE TABLE stg.ChangeLog;

    INSERT stg.Cities SELECT @LoadDate, CityID, Name, Region FROM GemoGoDB.dbo.Cities;
    INSERT stg.Customers SELECT @LoadDate, CustomerID, FullName, Email, Phone, CityID, Segment, RegisteredAt
    FROM GemoGoDB.dbo.Customers;
    INSERT stg.Restaurants SELECT @LoadDate, RestaurantID, Name, CuisineType, CityID, CommissionRate, JoinedAt, IsActive
    FROM GemoGoDB.dbo.Restaurants;
    INSERT stg.MenuItems SELECT @LoadDate, MenuItemID, RestaurantID, Name, Category, Price, IsAvailable
    FROM GemoGoDB.dbo.MenuItems;
    INSERT stg.Couriers SELECT @LoadDate, CourierID, FullName, VehicleType, CityID, HiredAt
    FROM GemoGoDB.dbo.Couriers;
    INSERT stg.Orders SELECT @LoadDate, OrderID, CustomerID, RestaurantID, CourierID, Status,
        PlacedAt, AcceptedAt, PickedUpAt, DeliveredAt, CancelledAt, PaymentMethod, PromoCode,
        IsScheduled, DeliveryFee, TipAmount
    FROM GemoGoDB.dbo.Orders;
    INSERT stg.OrderItems SELECT @LoadDate, OrderID, LineNumber, MenuItemID, Quantity, UnitPrice, DiscountAmount
    FROM GemoGoDB.dbo.OrderItems;
    INSERT stg.Ratings SELECT @LoadDate, OrderID, RestaurantStars, CourierStars, RatedAt
    FROM GemoGoDB.dbo.Ratings;
    INSERT stg.ChangeLog SELECT @LoadDate, ChangeID, TableName, RecordID, ColumnName, OldValue, NewValue, ChangedAt
    FROM GemoGoDB.dbo.ChangeLog;

    INSERT etl.LoadLog (LoadDate, StepName, Status, FinishedAt, RowsRead, RowsInserted, RowsUpdated, RowsRejected)
    SELECT @LoadDate, N'Extract.' + v.SourceTable, N'Succeeded', SYSDATETIME(), v.RowsRead, 0, 0, 0
    FROM (VALUES
        (N'Cities', (SELECT COUNT(*) FROM stg.Cities)),
        (N'Customers', (SELECT COUNT(*) FROM stg.Customers)),
        (N'Restaurants', (SELECT COUNT(*) FROM stg.Restaurants)),
        (N'MenuItems', (SELECT COUNT(*) FROM stg.MenuItems)),
        (N'Couriers', (SELECT COUNT(*) FROM stg.Couriers)),
        (N'Orders', (SELECT COUNT(*) FROM stg.Orders)),
        (N'OrderItems', (SELECT COUNT(*) FROM stg.OrderItems)),
        (N'Ratings', (SELECT COUNT(*) FROM stg.Ratings)),
        (N'ChangeLog', (SELECT COUNT(*) FROM stg.ChangeLog))
    ) AS v(SourceTable, RowsRead);
END;
GO

-- =====================================================================
-- STEP 2 - DIMENSION LOADS
-- =====================================================================

CREATE OR ALTER PROCEDURE etl.usp_LoadDimCustomer
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Customers', CAST(s.CustomerID AS NVARCHAR(50)),
           N'Phone format is not standardized; phone is excluded from the warehouse design', N'Flagged'
    FROM stg.Customers s
    WHERE s.CustomerID IN (2, 3)
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate AND rr.SourceTable = N'Customers'
            AND rr.SourceKey = CAST(s.CustomerID AS NVARCHAR(50))
            AND rr.Reason = N'Phone format is not standardized; phone is excluded from the warehouse design'
            AND rr.Action = N'Flagged');
    SET @RowsRejected += @@ROWCOUNT;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Customers', CAST(s.CustomerID AS NVARCHAR(50)),
           N'Email is NULL and is excluded from the warehouse design', N'Flagged'
    FROM stg.Customers s
    WHERE s.CustomerID = 3 AND s.Email IS NULL
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate AND rr.SourceTable = N'Customers'
            AND rr.SourceKey = CAST(s.CustomerID AS NVARCHAR(50))
            AND rr.Reason = N'Email is NULL and is excluded from the warehouse design'
            AND rr.Action = N'Flagged');
    SET @RowsRejected += @@ROWCOUNT;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Customers', CAST(s.CustomerID AS NVARCHAR(50)),
           N'Possible duplicate of CustomerID ' + CAST(c.CustomerID AS NVARCHAR(20)) + N'; retained separately for steward review',
           N'Flagged'
    FROM stg.Customers s
    JOIN stg.Customers c
      ON s.CustomerID > c.CustomerID
     AND LOWER(LTRIM(RTRIM(s.FullName))) = LOWER(LTRIM(RTRIM(c.FullName)))
     AND s.Phone = c.Phone
     AND s.CityID = c.CityID
    WHERE NOT EXISTS (
        SELECT 1 FROM etl.RejectedRows rr
        WHERE rr.LoadDate = @LoadDate
          AND rr.SourceTable = N'Customers'
          AND rr.SourceKey = CAST(s.CustomerID AS NVARCHAR(50))
          AND rr.Action = N'Flagged');
    SET @RowsRejected += @@ROWCOUNT;

    UPDATE c
    SET c.FullName = s.FullName
    FROM dim.Customer AS c
    JOIN stg.Customers AS s ON s.CustomerID = c.CustomerID
    WHERE c.FullName <> s.FullName;
    SET @RowsUpdated += @@ROWCOUNT;

    DECLARE @Before INT = (SELECT COUNT(*) FROM dim.Customer);

    -- Rebuild history once for each business key that is not in the dimension yet.
    DECLARE @CustomerID INT,
            @FullName NVARCHAR(100),
            @CityID INT,
            @Segment NVARCHAR(10),
            @RegisteredAt DATETIME2(0);

    DECLARE customer_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT s.CustomerID, s.FullName, s.CityID, s.Segment, s.RegisteredAt
        FROM stg.Customers AS s
        WHERE s.CustomerID IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dim.Customer d WHERE d.CustomerID = s.CustomerID);

    OPEN customer_cur;
    FETCH NEXT FROM customer_cur INTO @CustomerID, @FullName, @CityID, @Segment, @RegisteredAt;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @PointDate DATE;
        DECLARE @InitialCityID INT =
            COALESCE(
                TRY_CONVERT(INT, (
                    SELECT TOP (1) cl.OldValue
                    FROM stg.ChangeLog cl
                    WHERE cl.TableName = N'Customers'
                      AND cl.RecordID = @CustomerID
                      AND cl.ColumnName = N'CityID'
                    ORDER BY cl.ChangedAt
                )),
                @CityID
            );
        DECLARE @InitialSegment NVARCHAR(10) =
            COALESCE(
                (SELECT TOP (1) cl.OldValue
                 FROM stg.ChangeLog cl
                 WHERE cl.TableName = N'Customers'
                   AND cl.RecordID = @CustomerID
                   AND cl.ColumnName = N'Segment'
                 ORDER BY cl.ChangedAt),
                @Segment
            );

        DECLARE @CustomerCity NVARCHAR(50);
        DECLARE @CustomerRegion NVARCHAR(50);
        DECLARE @PointCityID INT;
        DECLARE @PointSegment NVARCHAR(10);

        CREATE TABLE #CustPoints (
            PointDate DATE PRIMARY KEY,
            CityID INT NOT NULL,
            Segment NVARCHAR(10) NOT NULL
        );

        INSERT #CustPoints (PointDate, CityID, Segment)
        VALUES (CAST(@RegisteredAt AS DATE), @InitialCityID, @InitialSegment);

        DECLARE point_cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT DISTINCT CAST(cl.ChangedAt AS DATE)
            FROM stg.ChangeLog cl
            WHERE cl.TableName = N'Customers'
              AND cl.RecordID = @CustomerID
              AND cl.ColumnName IN (N'CityID', N'Segment')
              AND CAST(cl.ChangedAt AS DATE) >= CAST(@RegisteredAt AS DATE);

        OPEN point_cur;
        FETCH NEXT FROM point_cur INTO @PointDate;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @PointCityID =
                COALESCE(
                    (SELECT TOP (1) TRY_CONVERT(INT, cl.NewValue)
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Customers'
                       AND cl.RecordID = @CustomerID
                       AND cl.ColumnName = N'CityID'
                       AND CAST(cl.ChangedAt AS DATE) <= @PointDate
                     ORDER BY cl.ChangedAt DESC),
                    (SELECT TOP (1) TRY_CONVERT(INT, cl.OldValue)
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Customers'
                       AND cl.RecordID = @CustomerID
                       AND cl.ColumnName = N'CityID'
                       AND CAST(cl.ChangedAt AS DATE) > @PointDate
                     ORDER BY cl.ChangedAt),
                    @CityID
                );

            SELECT @PointSegment =
                COALESCE(
                    (SELECT TOP (1) cl.NewValue
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Customers'
                       AND cl.RecordID = @CustomerID
                       AND cl.ColumnName = N'Segment'
                       AND CAST(cl.ChangedAt AS DATE) <= @PointDate
                     ORDER BY cl.ChangedAt DESC),
                    (SELECT TOP (1) cl.OldValue
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Customers'
                       AND cl.RecordID = @CustomerID
                       AND cl.ColumnName = N'Segment'
                       AND CAST(cl.ChangedAt AS DATE) > @PointDate
                     ORDER BY cl.ChangedAt),
                    @Segment
                );

            IF NOT EXISTS (SELECT 1 FROM #CustPoints WHERE PointDate = @PointDate)
                INSERT #CustPoints (PointDate, CityID, Segment)
                VALUES (@PointDate, @PointCityID, @PointSegment);

            FETCH NEXT FROM point_cur INTO @PointDate;
        END;
        CLOSE point_cur;
        DEALLOCATE point_cur;

        CREATE TABLE #CustVersion (
            ValidFrom DATE PRIMARY KEY,
            ValidTo DATE NOT NULL,
            IsCurrent BIT NOT NULL,
            CityID INT NOT NULL,
            Segment NVARCHAR(10) NOT NULL
        );

        INSERT #CustVersion (ValidFrom, ValidTo, IsCurrent, CityID, Segment)
        SELECT p.PointDate,
               COALESCE(DATEADD(DAY, -1, LEAD(p.PointDate) OVER (ORDER BY p.PointDate)), '99991231'),
               CASE WHEN LEAD(p.PointDate) OVER (ORDER BY p.PointDate) IS NULL THEN 1 ELSE 0 END,
               p.CityID,
               p.Segment
        FROM #CustPoints p;

        INSERT dim.Customer
            (CustomerID, FullName, City, Region, Segment, RegisteredDate, ValidFrom, ValidTo, IsCurrent)
        SELECT @CustomerID,
               @FullName,
               ci.Name,
               ci.Region,
               v.Segment,
               CAST(@RegisteredAt AS DATE),
               v.ValidFrom,
               v.ValidTo,
               v.IsCurrent
        FROM #CustVersion v
        JOIN stg.Cities ci ON ci.CityID = v.CityID;

        DROP TABLE #CustVersion;
        DROP TABLE #CustPoints;

        FETCH NEXT FROM customer_cur INTO @CustomerID, @FullName, @CityID, @Segment, @RegisteredAt;
    END;
    CLOSE customer_cur;
    DEALLOCATE customer_cur;

    SET @RowsInserted += (SELECT COUNT(*) FROM dim.Customer) - @Before;

    -- Night 2: close and insert a new version for changed type 2 attributes.
    DECLARE @ChangeDate DATE;
    DECLARE @CurrentKey INT;

    DECLARE changed_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT s.CustomerID
        FROM stg.Customers s
        JOIN dim.Customer d ON d.CustomerID = s.CustomerID AND d.IsCurrent = 1
        JOIN stg.Cities ci ON ci.CityID = s.CityID
        WHERE d.City <> ci.Name
           OR d.Region <> ci.Region
           OR d.Segment <> s.Segment;

    OPEN changed_cur;
    FETCH NEXT FROM changed_cur INTO @CustomerID;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SELECT @ChangeDate =
            (SELECT MIN(CAST(cl.ChangedAt AS DATE))
             FROM stg.ChangeLog cl
             WHERE cl.TableName = N'Customers'
               AND cl.RecordID = @CustomerID
               AND cl.ColumnName IN (N'CityID', N'Segment')
               AND CAST(cl.ChangedAt AS DATE) <= @LoadDate
               AND CAST(cl.ChangedAt AS DATE) >= COALESCE(
                   (SELECT TOP (1) ValidFrom FROM dim.Customer d2
                    WHERE d2.CustomerID = @CustomerID AND d2.IsCurrent = 1),
                   '19000101'));

        IF @ChangeDate IS NULL SET @ChangeDate = @LoadDate;

        SELECT @CurrentKey = d.CustomerKey
        FROM dim.Customer d
        WHERE d.CustomerID = @CustomerID AND d.IsCurrent = 1;

        UPDATE dim.Customer
        SET ValidTo = DATEADD(DAY, -1, @ChangeDate),
            IsCurrent = 0
        WHERE CustomerKey = @CurrentKey;
        SET @RowsUpdated += @@ROWCOUNT;

        SELECT @FullName = s.FullName,
               @CityID = s.CityID,
               @Segment = s.Segment
        FROM stg.Customers s
        WHERE s.CustomerID = @CustomerID;

        SELECT @CustomerCity = ci.Name,
               @CustomerRegion = ci.Region
        FROM stg.Cities ci
        WHERE ci.CityID = @CityID;

        INSERT dim.Customer
            (CustomerID, FullName, City, Region, Segment, RegisteredDate, ValidFrom, ValidTo, IsCurrent)
        SELECT @CustomerID,
               @FullName,
               @CustomerCity,
               @CustomerRegion,
               @Segment,
               CAST(RegisteredAt AS DATE),
               @ChangeDate,
               '99991231',
               1
        FROM stg.Customers
        WHERE CustomerID = @CustomerID;
        SET @RowsInserted += @@ROWCOUNT;

        FETCH NEXT FROM changed_cur INTO @CustomerID;
    END;
    CLOSE changed_cur;
    DEALLOCATE changed_cur;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_LoadDimCourier
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    UPDATE c
    SET c.FullName = s.FullName
    FROM dim.Courier c
    JOIN stg.Couriers s ON s.CourierID = c.CourierID
    WHERE c.FullName <> s.FullName;
    SET @RowsUpdated += @@ROWCOUNT;

    DECLARE @Before INT = (SELECT COUNT(*) FROM dim.Courier);
    DECLARE @CourierID INT, @FullName NVARCHAR(100), @VehicleType NVARCHAR(10),
            @CityID INT, @HiredAt DATE;

    DECLARE courier_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT s.CourierID, s.FullName, s.VehicleType, s.CityID, s.HiredAt
        FROM stg.Couriers s
        WHERE s.CourierID IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dim.Courier d WHERE d.CourierID = s.CourierID);

    OPEN courier_cur;
    FETCH NEXT FROM courier_cur INTO @CourierID, @FullName, @VehicleType, @CityID, @HiredAt;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        DECLARE @InitialVehicle NVARCHAR(10) =
            COALESCE(
                (SELECT TOP (1) cl.OldValue
                 FROM stg.ChangeLog cl
                 WHERE cl.TableName = N'Couriers'
                   AND cl.RecordID = @CourierID
                   AND cl.ColumnName = N'VehicleType'
                 ORDER BY cl.ChangedAt),
                @VehicleType
            );

        DECLARE @PointDate DATE;
        DECLARE @PointVehicle NVARCHAR(10);

        CREATE TABLE #CourierPoints (
            PointDate DATE PRIMARY KEY,
            VehicleType NVARCHAR(10) NOT NULL
        );
        INSERT #CourierPoints VALUES (@HiredAt, @InitialVehicle);

        DECLARE courier_point_cur CURSOR LOCAL FAST_FORWARD FOR
            SELECT DISTINCT CAST(cl.ChangedAt AS DATE)
            FROM stg.ChangeLog cl
            WHERE cl.TableName = N'Couriers'
              AND cl.RecordID = @CourierID
              AND cl.ColumnName = N'VehicleType'
              AND CAST(cl.ChangedAt AS DATE) >= @HiredAt;
        OPEN courier_point_cur;
        FETCH NEXT FROM courier_point_cur INTO @PointDate;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            SELECT @PointVehicle =
                COALESCE(
                    (SELECT TOP (1) cl.NewValue
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Couriers'
                       AND cl.RecordID = @CourierID
                       AND cl.ColumnName = N'VehicleType'
                       AND CAST(cl.ChangedAt AS DATE) <= @PointDate
                     ORDER BY cl.ChangedAt DESC),
                    (SELECT TOP (1) cl.OldValue
                     FROM stg.ChangeLog cl
                     WHERE cl.TableName = N'Couriers'
                       AND cl.RecordID = @CourierID
                       AND cl.ColumnName = N'VehicleType'
                       AND CAST(cl.ChangedAt AS DATE) > @PointDate
                     ORDER BY cl.ChangedAt),
                    @VehicleType
                );
            IF NOT EXISTS (SELECT 1 FROM #CourierPoints WHERE PointDate = @PointDate)
                INSERT #CourierPoints VALUES (@PointDate, @PointVehicle);
            FETCH NEXT FROM courier_point_cur INTO @PointDate;
        END;
        CLOSE courier_point_cur;
        DEALLOCATE courier_point_cur;

        INSERT dim.Courier
            (CourierID, FullName, VehicleType, City, Region, HiredDate, ValidFrom, ValidTo, IsCurrent)
        SELECT @CourierID,
               @FullName,
               p.VehicleType,
               ci.Name,
               ci.Region,
               @HiredAt,
               p.PointDate,
               COALESCE(DATEADD(DAY, -1, LEAD(p.PointDate) OVER (ORDER BY p.PointDate)), '99991231'),
               CASE WHEN LEAD(p.PointDate) OVER (ORDER BY p.PointDate) IS NULL THEN 1 ELSE 0 END
        FROM #CourierPoints p
        CROSS JOIN stg.Cities ci
        WHERE ci.CityID = @CityID;

        DROP TABLE #CourierPoints;
        FETCH NEXT FROM courier_cur INTO @CourierID, @FullName, @VehicleType, @CityID, @HiredAt;
    END;
    CLOSE courier_cur;
    DEALLOCATE courier_cur;

    SET @RowsInserted += (SELECT COUNT(*) FROM dim.Courier) - @Before;

    DECLARE @ChangeDate DATE, @CurrentCourierKey INT;
    DECLARE changed_courier_cur CURSOR LOCAL FAST_FORWARD FOR
        SELECT s.CourierID
        FROM stg.Couriers s
        JOIN dim.Courier d ON d.CourierID = s.CourierID AND d.IsCurrent = 1
        WHERE d.VehicleType <> s.VehicleType;
    OPEN changed_courier_cur;
    FETCH NEXT FROM changed_courier_cur INTO @CourierID;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SELECT @ChangeDate = CAST(MIN(cl.ChangedAt) AS DATE)
        FROM stg.ChangeLog cl
        WHERE cl.TableName = N'Couriers'
          AND cl.RecordID = @CourierID
          AND cl.ColumnName = N'VehicleType'
          AND CAST(cl.ChangedAt AS DATE) <= @LoadDate;
        IF @ChangeDate IS NULL SET @ChangeDate = @LoadDate;

        SELECT @CurrentCourierKey = CourierKey
        FROM dim.Courier
        WHERE CourierID = @CourierID AND IsCurrent = 1;

        UPDATE dim.Courier
        SET ValidTo = DATEADD(DAY, -1, @ChangeDate),
            IsCurrent = 0
        WHERE CourierKey = @CurrentCourierKey;
        SET @RowsUpdated += @@ROWCOUNT;

        SELECT @FullName = s.FullName,
               @VehicleType = s.VehicleType,
               @CityID = s.CityID,
               @HiredAt = s.HiredAt
        FROM stg.Couriers s
        WHERE s.CourierID = @CourierID;

        INSERT dim.Courier
            (CourierID, FullName, VehicleType, City, Region, HiredDate, ValidFrom, ValidTo, IsCurrent)
        SELECT @CourierID, @FullName, @VehicleType, ci.Name, ci.Region, @HiredAt,
               @ChangeDate, '99991231', 1
        FROM stg.Cities ci
        WHERE ci.CityID = @CityID;
        SET @RowsInserted += @@ROWCOUNT;

        FETCH NEXT FROM changed_courier_cur INTO @CourierID;
    END;
    CLOSE changed_courier_cur;
    DEALLOCATE changed_courier_cur;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_LoadDimRestaurant
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    IF EXISTS (
        SELECT 1 FROM stg.Restaurants
        WHERE LOWER(LTRIM(RTRIM(CuisineType))) = N'georgian'
    )
    BEGIN
        INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
        SELECT DISTINCT @LoadDate, N'Restaurants', CAST(RestaurantID AS NVARCHAR(50)),
               N'Casing corrected in CuisineType', N'Fixed'
        FROM stg.Restaurants
        WHERE LOWER(LTRIM(RTRIM(CuisineType))) = N'georgian'
          AND LTRIM(RTRIM(CuisineType)) COLLATE Latin1_General_100_BIN2 <> N'Georgian' COLLATE Latin1_General_100_BIN2
          AND NOT EXISTS (
              SELECT 1 FROM etl.RejectedRows rr
              WHERE rr.LoadDate = @LoadDate
                AND rr.SourceTable = N'Restaurants'
                AND rr.SourceKey = CAST(stg.Restaurants.RestaurantID AS NVARCHAR(50))
                AND rr.Reason = N'Casing corrected in CuisineType'
                AND rr.Action = N'Fixed');
        SET @RowsRejected = @@ROWCOUNT;
    END;

    UPDATE r
    SET r.RestaurantName = s.Name,
        r.CuisineType = CASE WHEN LOWER(s.CuisineType) = N'georgian' THEN N'Georgian' ELSE s.CuisineType END,
        r.City = ci.Name,
        r.Region = ci.Region,
        r.CurrentCommissionRate = s.CommissionRate,
        r.IsActive = s.IsActive,
        r.JoinedDate = s.JoinedAt
    FROM dim.Restaurant r
    JOIN stg.Restaurants s ON s.RestaurantID = r.RestaurantID
    JOIN stg.Cities ci ON ci.CityID = s.CityID
    WHERE r.RestaurantName <> s.Name
       OR r.CuisineType <> CASE WHEN LOWER(s.CuisineType) = N'georgian' THEN N'Georgian' ELSE s.CuisineType END
       OR r.City <> ci.Name
       OR r.Region <> ci.Region
       OR r.CurrentCommissionRate <> s.CommissionRate
       OR r.IsActive <> s.IsActive
       OR r.JoinedDate <> s.JoinedAt;
    SET @RowsUpdated += @@ROWCOUNT;

    INSERT dim.Restaurant
        (RestaurantID, RestaurantName, CuisineType, City, Region, CurrentCommissionRate, IsActive, JoinedDate)
    SELECT s.RestaurantID,
           s.Name,
           CASE WHEN LOWER(s.CuisineType) = N'georgian' THEN N'Georgian' ELSE s.CuisineType END,
           ci.Name,
           ci.Region,
           s.CommissionRate,
           s.IsActive,
           s.JoinedAt
    FROM stg.Restaurants s
    JOIN stg.Cities ci ON ci.CityID = s.CityID
    WHERE NOT EXISTS (SELECT 1 FROM dim.Restaurant d WHERE d.RestaurantID = s.RestaurantID);
    SET @RowsInserted += @@ROWCOUNT;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_LoadDimMenuItem
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'MenuItems', CAST(s.MenuItemID AS NVARCHAR(50)),
           N'Category casing corrected from main to Main', N'Fixed'
    FROM stg.MenuItems s
    WHERE LOWER(LTRIM(RTRIM(s.Category))) = N'main'
      AND LTRIM(RTRIM(s.Category)) COLLATE Latin1_General_100_BIN2 <> N'Main' COLLATE Latin1_General_100_BIN2
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate
            AND rr.SourceTable = N'MenuItems'
            AND rr.SourceKey = CAST(s.MenuItemID AS NVARCHAR(50))
            AND rr.Reason = N'Category casing corrected from main to Main'
            AND rr.Action = N'Fixed');
    SET @RowsRejected += @@ROWCOUNT;

    UPDATE m
    SET m.MenuItemName = s.Name,
        m.Category = CASE WHEN LOWER(LTRIM(RTRIM(s.Category))) = N'main' THEN N'Main' ELSE s.Category END,
        m.IsAvailable = s.IsAvailable
    FROM dim.MenuItem m
    JOIN stg.MenuItems s ON s.MenuItemID = m.MenuItemID
    WHERE m.MenuItemName <> s.Name
       OR m.Category <> CASE WHEN LOWER(LTRIM(RTRIM(s.Category))) = N'main' THEN N'Main' ELSE s.Category END
       OR m.IsAvailable <> s.IsAvailable;
    SET @RowsUpdated += @@ROWCOUNT;

    INSERT dim.MenuItem (MenuItemID, MenuItemName, Category, IsAvailable)
    SELECT s.MenuItemID, s.Name,
           CASE WHEN LOWER(LTRIM(RTRIM(s.Category))) = N'main' THEN N'Main' ELSE s.Category END,
           s.IsAvailable
    FROM stg.MenuItems s
    WHERE NOT EXISTS (SELECT 1 FROM dim.MenuItem d WHERE d.MenuItemID = s.MenuItemID);
    SET @RowsInserted += @@ROWCOUNT;
END;
GO

-- =====================================================================
-- STEP 3 - FACT LOADS
-- =====================================================================

CREATE OR ALTER PROCEDURE etl.usp_LoadFactOrderLine
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'OrderItems',
           CONCAT(CAST(i.OrderID AS NVARCHAR(20)), N'/', CAST(i.LineNumber AS NVARCHAR(20))),
           N'Quantity must be greater than zero', N'Rejected'
    FROM stg.OrderItems i
    WHERE (i.Quantity IS NULL OR i.Quantity <= 0)
      AND NOT EXISTS (
          SELECT 1
          FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate
            AND rr.SourceTable = N'OrderItems'
            AND rr.SourceKey = CONCAT(CAST(i.OrderID AS NVARCHAR(20)), N'/', CAST(i.LineNumber AS NVARCHAR(20)))
            AND rr.Action = N'Rejected');
    SET @RowsRejected = @@ROWCOUNT;

    ;WITH SourceLine AS (
        SELECT i.*,
               o.PlacedAt,
               o.CustomerID,
               o.RestaurantID,
               o.PaymentMethod,
               o.PromoCode,
               o.IsScheduled,
               r.CommissionRate AS CurrentCommission
        FROM stg.OrderItems i
        JOIN stg.Orders o ON o.OrderID = i.OrderID
        JOIN stg.Restaurants r ON r.RestaurantID = o.RestaurantID
        WHERE i.Quantity IS NOT NULL
          AND i.Quantity > 0
          AND i.UnitPrice IS NOT NULL
          AND i.DiscountAmount IS NOT NULL
    )
    INSERT fact.OrderLine
        (OrderDateKey, CustomerKey, RestaurantKey, MenuItemKey, OrderFlagsKey,
         OrderID, LineNumber, Quantity, GrossAmount, DiscountAmount, NetAmount, CommissionAmount)
    SELECT
        CONVERT(INT, CONVERT(CHAR(8), CAST(s.PlacedAt AS DATE), 112)),
        COALESCE((
            SELECT TOP (1) c.CustomerKey
            FROM dim.Customer c
            WHERE c.CustomerID = s.CustomerID
              AND CAST(s.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
            ORDER BY c.ValidFrom DESC
        ), -1),
        COALESCE((
            SELECT d.RestaurantKey FROM dim.Restaurant d
            WHERE d.RestaurantID = s.RestaurantID
        ), -1),
        COALESCE((
            SELECT d.MenuItemKey FROM dim.MenuItem d
            WHERE d.MenuItemID = s.MenuItemID
        ), -1),
        COALESCE((
            SELECT d.OrderFlagsKey
            FROM dim.OrderFlags d
            WHERE d.PaymentMethod =
                  CASE WHEN s.PaymentMethod IN (N'Card', N'Cash') THEN s.PaymentMethod ELSE N'Unknown' END
              AND d.HasPromo = CASE WHEN s.PromoCode IS NULL THEN N'No' ELSE N'Yes' END
              AND d.IsScheduled = CASE WHEN s.IsScheduled = 1 THEN N'Yes' ELSE N'No' END
        ), -1),
        s.OrderID,
        s.LineNumber,
        s.Quantity,
        s.Quantity * s.UnitPrice,
        s.DiscountAmount,
        (s.Quantity * s.UnitPrice) - s.DiscountAmount,
        ((s.Quantity * s.UnitPrice) - s.DiscountAmount) *
        COALESCE(
            (SELECT TOP (1) TRY_CONVERT(DECIMAL(4,3), cl.NewValue)
             FROM stg.ChangeLog cl
             WHERE cl.TableName = N'Restaurants'
               AND cl.RecordID = s.RestaurantID
               AND cl.ColumnName = N'CommissionRate'
               AND CAST(cl.ChangedAt AS DATE) <= CAST(s.PlacedAt AS DATE)
             ORDER BY cl.ChangedAt DESC),
            (SELECT TOP (1) TRY_CONVERT(DECIMAL(4,3), cl.OldValue)
             FROM stg.ChangeLog cl
             WHERE cl.TableName = N'Restaurants'
               AND cl.RecordID = s.RestaurantID
               AND cl.ColumnName = N'CommissionRate'
               AND CAST(cl.ChangedAt AS DATE) > CAST(s.PlacedAt AS DATE)
             ORDER BY cl.ChangedAt),
            s.CurrentCommission
        )
    FROM SourceLine s
    WHERE NOT EXISTS (
        SELECT 1 FROM fact.OrderLine f
        WHERE f.OrderID = s.OrderID
          AND f.LineNumber = s.LineNumber
    );
    SET @RowsInserted = @@ROWCOUNT;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_LoadFactOrderDelivery
    @LoadDate DATE,
    @RowsInserted INT OUTPUT,
    @RowsUpdated INT OUTPUT,
    @RowsRejected INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @RowsInserted = 0;
    SET @RowsUpdated = 0;
    SET @RowsRejected = 0;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Orders', CAST(o.OrderID AS NVARCHAR(50)),
           N'TipAmount cannot be negative; defaulted to zero', N'Defaulted'
    FROM stg.Orders o
    WHERE o.TipAmount IS NOT NULL AND o.TipAmount < 0
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate
            AND rr.SourceTable = N'Orders'
            AND rr.SourceKey = CAST(o.OrderID AS NVARCHAR(50))
            AND rr.Action = N'Defaulted');
    SET @RowsRejected = @@ROWCOUNT;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Ratings', CAST(r.OrderID AS NVARCHAR(50)),
           N'Rating stars must be between 1 and 5; invalid rating defaulted to NULL', N'Defaulted'
    FROM stg.Ratings r
    WHERE (r.RestaurantStars NOT BETWEEN 1 AND 5
       OR (r.CourierStars IS NOT NULL AND r.CourierStars NOT BETWEEN 1 AND 5))
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate
            AND rr.SourceTable = N'Ratings'
            AND rr.SourceKey = CAST(r.OrderID AS NVARCHAR(50))
            AND rr.Action = N'Defaulted');
    SET @RowsRejected += @@ROWCOUNT;

    INSERT etl.RejectedRows (LoadDate, SourceTable, SourceKey, Reason, Action)
    SELECT @LoadDate, N'Orders', CAST(o.OrderID AS NVARCHAR(50)),
           CASE WHEN o.Status = N'Delivered' AND o.DeliveredAt IS NULL
                THEN N'Delivered order has no delivery timestamp; flagged for review'
                ELSE N'Delivery timestamp precedes pickup timestamp; flagged for review' END,
           N'Flagged'
    FROM stg.Orders o
    WHERE ((o.Status = N'Delivered' AND o.DeliveredAt IS NULL)
       OR (o.DeliveredAt IS NOT NULL AND o.PickedUpAt IS NOT NULL AND o.DeliveredAt < o.PickedUpAt))
      AND NOT EXISTS (
          SELECT 1 FROM etl.RejectedRows rr
          WHERE rr.LoadDate = @LoadDate
            AND rr.SourceTable = N'Orders'
            AND rr.SourceKey = CAST(o.OrderID AS NVARCHAR(50))
            AND rr.Action = N'Flagged'
            AND rr.Reason = CASE WHEN o.Status = N'Delivered' AND o.DeliveredAt IS NULL
                                 THEN N'Delivered order has no delivery timestamp; flagged for review'
                                 ELSE N'Delivery timestamp precedes pickup timestamp; flagged for review' END);
    SET @RowsRejected += @@ROWCOUNT;

    CREATE TABLE #FactChanges (ActionName NVARCHAR(10));

    ;WITH CurrentLines AS (
        SELECT i.OrderID,
               SUM(CASE WHEN i.Quantity > 0 THEN i.Quantity ELSE 0 END) AS ItemCount,
               SUM(CASE WHEN i.Quantity > 0
                        THEN (i.Quantity * i.UnitPrice) - i.DiscountAmount ELSE 0 END) AS FoodAmount
        FROM stg.OrderItems i
        GROUP BY i.OrderID
    ),
    S AS (
        SELECT o.*,
               COALESCE(cl.ItemCount, 0) AS ItemCount,
               COALESCE(cl.FoodAmount, 0) AS FoodAmount,
               CASE WHEN rt.RestaurantStars BETWEEN 1 AND 5 THEN rt.RestaurantStars END AS RestaurantStars,
               CASE WHEN rt.CourierStars BETWEEN 1 AND 5 THEN rt.CourierStars END AS CourierStars
        FROM stg.Orders o
        LEFT JOIN CurrentLines cl ON cl.OrderID = o.OrderID
        LEFT JOIN stg.Ratings rt ON rt.OrderID = o.OrderID
    )
    MERGE fact.OrderDelivery WITH (HOLDLOCK) AS d
    USING S
      ON d.OrderID = S.OrderID
    WHEN MATCHED AND (
        d.OrderStatus <> S.Status
        OR d.AcceptedDateKey <> CASE WHEN S.AcceptedAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.AcceptedAt AS DATE), 112))
                                     WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END
        OR d.PickedUpDateKey <> CASE WHEN S.PickedUpAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.PickedUpAt AS DATE), 112))
                                     WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END
        OR d.DeliveredDateKey <> CASE WHEN S.DeliveredAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.DeliveredAt AS DATE), 112))
                                      WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END
        OR d.CancelledDateKey <> CASE WHEN S.CancelledAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.CancelledAt AS DATE), 112))
                                      ELSE -2 END
        OR d.CourierKey <> COALESCE((
              SELECT TOP (1) c.CourierKey
              FROM dim.Courier c
              WHERE c.CourierID = S.CourierID
                AND CAST(S.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
              ORDER BY c.ValidFrom DESC
          ), CASE WHEN S.Status = N'Cancelled' AND S.CourierID IS NULL THEN -2 ELSE -1 END)
        OR d.FoodAmount <> S.FoodAmount
        OR d.DeliveryFee <> S.DeliveryFee
        OR d.TipAmount <> CASE WHEN S.TipAmount IS NULL OR S.TipAmount < 0 THEN 0 ELSE S.TipAmount END
        OR d.RestaurantStars <> S.RestaurantStars
        OR (d.RestaurantStars IS NULL AND S.RestaurantStars IS NOT NULL)
        OR (d.RestaurantStars IS NOT NULL AND S.RestaurantStars IS NULL)
        OR d.CourierStars <> S.CourierStars
        OR (d.CourierStars IS NULL AND S.CourierStars IS NOT NULL)
        OR (d.CourierStars IS NOT NULL AND S.CourierStars IS NULL)
        OR d.IsSuspicious <> CASE WHEN S.DeliveredAt IS NOT NULL AND S.PickedUpAt IS NOT NULL
                                      AND S.DeliveredAt < S.PickedUpAt THEN 1
                                  WHEN S.Status = N'Delivered' AND S.DeliveredAt IS NULL THEN 1
                                                            ELSE 0 END
                                  ) THEN UPDATE SET
        d.OrderStatus = S.Status,
        d.AcceptedDateKey = CASE WHEN S.AcceptedAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.AcceptedAt AS DATE), 112))
                                 WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
        d.PickedUpDateKey = CASE WHEN S.PickedUpAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.PickedUpAt AS DATE), 112))
                                 WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
        d.DeliveredDateKey = CASE WHEN S.DeliveredAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.DeliveredAt AS DATE), 112))
                                  WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
        d.CancelledDateKey = CASE WHEN S.CancelledAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.CancelledAt AS DATE), 112))
                                  ELSE -2 END,
        d.CustomerKey = COALESCE((
            SELECT TOP (1) c.CustomerKey FROM dim.Customer c
            WHERE c.CustomerID = S.CustomerID
              AND CAST(S.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
            ORDER BY c.ValidFrom DESC
        ), -1),
        d.RestaurantKey = COALESCE((SELECT RestaurantKey FROM dim.Restaurant WHERE RestaurantID = S.RestaurantID), -1),
        d.CourierKey = COALESCE((
            SELECT TOP (1) c.CourierKey FROM dim.Courier c
            WHERE c.CourierID = S.CourierID
              AND CAST(S.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
            ORDER BY c.ValidFrom DESC
        ), CASE WHEN S.Status = N'Cancelled' AND S.CourierID IS NULL THEN -2 ELSE -1 END),
        d.OrderFlagsKey = COALESCE((
            SELECT f.OrderFlagsKey
            FROM dim.OrderFlags f
            WHERE f.PaymentMethod = CASE WHEN S.PaymentMethod IN (N'Card', N'Cash') THEN S.PaymentMethod ELSE N'Unknown' END
              AND f.HasPromo = CASE WHEN S.PromoCode IS NULL THEN N'No' ELSE N'Yes' END
              AND f.IsScheduled = CASE WHEN S.IsScheduled = 1 THEN N'Yes' ELSE N'No' END
        ), -1),
        d.PromoCode = S.PromoCode,
        d.ItemCount = S.ItemCount,
        d.FoodAmount = S.FoodAmount,
        d.DeliveryFee = S.DeliveryFee,
        d.TipAmount = CASE WHEN S.TipAmount IS NULL OR S.TipAmount < 0 THEN 0 ELSE S.TipAmount END,
        d.MinutesToAccept = CASE WHEN S.AcceptedAt IS NOT NULL AND S.AcceptedAt >= S.PlacedAt
                                 THEN DATEDIFF(MINUTE, S.PlacedAt, S.AcceptedAt) ELSE NULL END,
        d.MinutesToPickUp = CASE WHEN S.DeliveredAt IS NOT NULL AND S.PickedUpAt IS NOT NULL
                                      AND S.DeliveredAt < S.PickedUpAt THEN NULL
                                 WHEN S.PickedUpAt IS NOT NULL AND S.PickedUpAt >= S.PlacedAt
                                 THEN DATEDIFF(MINUTE, S.PlacedAt, S.PickedUpAt) ELSE NULL END,
        d.MinutesToDeliver = CASE WHEN S.DeliveredAt IS NOT NULL AND S.DeliveredAt >= S.PlacedAt
                                  THEN DATEDIFF(MINUTE, S.PlacedAt, S.DeliveredAt) ELSE NULL END,
        d.RestaurantStars = S.RestaurantStars,
        d.CourierStars = S.CourierStars,
        d.IsSuspicious = CASE WHEN S.DeliveredAt IS NOT NULL AND S.PickedUpAt IS NOT NULL
                                  AND S.DeliveredAt < S.PickedUpAt THEN 1
                              WHEN S.Status = N'Delivered' AND S.DeliveredAt IS NULL THEN 1
                              ELSE 0 END
    WHEN NOT MATCHED BY TARGET THEN
        INSERT
            (PlacedDateKey, AcceptedDateKey, PickedUpDateKey, DeliveredDateKey, CancelledDateKey,
             CustomerKey, RestaurantKey, CourierKey, OrderFlagsKey, OrderID, OrderStatus, PromoCode,
             ItemCount, FoodAmount, DeliveryFee, TipAmount, MinutesToAccept, MinutesToPickUp,
             MinutesToDeliver, RestaurantStars, CourierStars, IsSuspicious)
        VALUES
            (CONVERT(INT, CONVERT(CHAR(8), CAST(S.PlacedAt AS DATE), 112)),
             CASE WHEN S.AcceptedAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.AcceptedAt AS DATE), 112))
                  WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
             CASE WHEN S.PickedUpAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.PickedUpAt AS DATE), 112))
                  WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
             CASE WHEN S.DeliveredAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.DeliveredAt AS DATE), 112))
                  WHEN S.Status = N'Cancelled' THEN -2 ELSE -1 END,
             CASE WHEN S.CancelledAt IS NOT NULL THEN CONVERT(INT, CONVERT(CHAR(8), CAST(S.CancelledAt AS DATE), 112))
                  ELSE -2 END,
             COALESCE((
                 SELECT TOP (1) c.CustomerKey FROM dim.Customer c
                 WHERE c.CustomerID = S.CustomerID
                   AND CAST(S.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
                 ORDER BY c.ValidFrom DESC
             ), -1),
             COALESCE((SELECT RestaurantKey FROM dim.Restaurant WHERE RestaurantID = S.RestaurantID), -1),
             COALESCE((
                 SELECT TOP (1) c.CourierKey FROM dim.Courier c
                 WHERE c.CourierID = S.CourierID
                   AND CAST(S.PlacedAt AS DATE) BETWEEN c.ValidFrom AND c.ValidTo
                 ORDER BY c.ValidFrom DESC
             ), CASE WHEN S.Status = N'Cancelled' AND S.CourierID IS NULL THEN -2 ELSE -1 END),
             COALESCE((
                 SELECT f.OrderFlagsKey
                 FROM dim.OrderFlags f
                 WHERE f.PaymentMethod = CASE WHEN S.PaymentMethod IN (N'Card', N'Cash') THEN S.PaymentMethod ELSE N'Unknown' END
                   AND f.HasPromo = CASE WHEN S.PromoCode IS NULL THEN N'No' ELSE N'Yes' END
                   AND f.IsScheduled = CASE WHEN S.IsScheduled = 1 THEN N'Yes' ELSE N'No' END
             ), -1),
             S.OrderID,
             S.Status,
             S.PromoCode,
             S.ItemCount,
             S.FoodAmount,
             S.DeliveryFee,
             CASE WHEN S.TipAmount IS NULL OR S.TipAmount < 0 THEN 0 ELSE S.TipAmount END,
             CASE WHEN S.AcceptedAt IS NOT NULL AND S.AcceptedAt >= S.PlacedAt
                  THEN DATEDIFF(MINUTE, S.PlacedAt, S.AcceptedAt) ELSE NULL END,
             CASE WHEN S.DeliveredAt IS NOT NULL AND S.PickedUpAt IS NOT NULL
                       AND S.DeliveredAt < S.PickedUpAt THEN NULL
                  WHEN S.PickedUpAt IS NOT NULL AND S.PickedUpAt >= S.PlacedAt
                  THEN DATEDIFF(MINUTE, S.PlacedAt, S.PickedUpAt) ELSE NULL END,
             CASE WHEN S.DeliveredAt IS NOT NULL AND S.DeliveredAt >= S.PlacedAt
                  THEN DATEDIFF(MINUTE, S.PlacedAt, S.DeliveredAt) ELSE NULL END,
             S.RestaurantStars,
             S.CourierStars,
             CASE WHEN S.DeliveredAt IS NOT NULL AND S.PickedUpAt IS NOT NULL
                       AND S.DeliveredAt < S.PickedUpAt THEN 1
                  WHEN S.Status = N'Delivered' AND S.DeliveredAt IS NULL THEN 1
                  ELSE 0 END)
    OUTPUT $action INTO #FactChanges(ActionName);

    SELECT @RowsInserted = COUNT(*) FROM #FactChanges WHERE ActionName = N'INSERT';
    SELECT @RowsUpdated = COUNT(*) FROM #FactChanges WHERE ActionName = N'UPDATE';
    DROP TABLE #FactChanges;
END;
GO

-- =====================================================================
-- STEP 4 - RECONCILIATION, LOGGING AND NIGHTLY ORCHESTRATION
-- =====================================================================

CREATE OR ALTER PROCEDURE etl.usp_CheckLoad
    @LoadDate DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF EXISTS (
        SELECT o.OrderID
        FROM GemoGoDB.dbo.Orders o
        LEFT JOIN fact.OrderDelivery f ON f.OrderID = o.OrderID
        WHERE f.OrderID IS NULL
    )
        THROW 50010, 'fact.OrderDelivery is missing at least one source order.', 1;

    IF EXISTS (
        SELECT o.OrderID
        FROM fact.OrderDelivery f
        LEFT JOIN GemoGoDB.dbo.Orders o ON o.OrderID = f.OrderID
        WHERE o.OrderID IS NULL
    )
        THROW 50011, 'fact.OrderDelivery contains an order that is not in GemoGoDB.', 1;

    IF EXISTS (
        SELECT i.OrderID, i.LineNumber
        FROM GemoGoDB.dbo.OrderItems i
        LEFT JOIN fact.OrderLine f
          ON f.OrderID = i.OrderID AND f.LineNumber = i.LineNumber
        LEFT JOIN etl.RejectedRows rr
          ON rr.SourceTable = N'OrderItems'
         AND rr.SourceKey = CONCAT(CAST(i.OrderID AS NVARCHAR(20)), N'/', CAST(i.LineNumber AS NVARCHAR(20)))
         AND rr.Action = N'Rejected'
         AND rr.LoadDate = @LoadDate
        WHERE f.OrderID IS NULL
          AND rr.RejectID IS NULL
    )
        THROW 50020, 'A source order line is neither loaded nor rejected.', 1;

    DECLARE @FactNet DECIMAL(18,2) =
        (SELECT SUM(NetAmount) FROM fact.OrderLine);
    DECLARE @SourceNet DECIMAL(18,2) =
        (SELECT SUM((Quantity * UnitPrice) - DiscountAmount)
         FROM GemoGoDB.dbo.OrderItems
         WHERE Quantity > 0);

    IF ISNULL(@FactNet, 0) <> ISNULL(@SourceNet, 0)
        THROW 50030, 'Fact net amount does not reconcile to the loaded source lines.', 1;

    DECLARE @RowsRead INT =
        (SELECT COUNT(*) FROM stg.Cities)
      + (SELECT COUNT(*) FROM stg.Customers)
      + (SELECT COUNT(*) FROM stg.Restaurants)
      + (SELECT COUNT(*) FROM stg.MenuItems)
      + (SELECT COUNT(*) FROM stg.Couriers)
      + (SELECT COUNT(*) FROM stg.Orders)
      + (SELECT COUNT(*) FROM stg.OrderItems)
      + (SELECT COUNT(*) FROM stg.Ratings)
      + (SELECT COUNT(*) FROM stg.ChangeLog);

    DECLARE @RowsRejected INT =
        (SELECT COUNT(*) FROM etl.RejectedRows WHERE LoadDate = @LoadDate AND Action = N'Rejected');

    IF @RowsRead > 0 AND (CAST(@RowsRejected AS DECIMAL(18,4)) / @RowsRead) > 0.05
        THROW 50040, 'More than 5 percent of rows read tonight were rejected.', 1;

    IF EXISTS (
        SELECT OrderID, COUNT(*)
        FROM fact.OrderDelivery
        GROUP BY OrderID
        HAVING COUNT(*) <> 1
    )
        THROW 50050, 'A delivery fact has duplicate OrderID rows.', 1;
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_RunNightly
    @LoadDate DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @LogID INT, @RowsRead INT,
            @RowsInserted INT, @RowsUpdated INT, @RowsRejected INT,
            @Error NVARCHAR(4000);

    -- Extract
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'Extract', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_Extract @LoadDate;

        SET @RowsRead =
            (SELECT COUNT(*) FROM stg.Cities)
          + (SELECT COUNT(*) FROM stg.Customers)
          + (SELECT COUNT(*) FROM stg.Restaurants)
          + (SELECT COUNT(*) FROM stg.MenuItems)
          + (SELECT COUNT(*) FROM stg.Couriers)
          + (SELECT COUNT(*) FROM stg.Orders)
          + (SELECT COUNT(*) FROM stg.OrderItems)
          + (SELECT COUNT(*) FROM stg.Ratings)
          + (SELECT COUNT(*) FROM stg.ChangeLog);

        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = @RowsRead, RowsInserted = 0, RowsUpdated = 0,
            RowsRejected = 0
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed',
            ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- dim.Customer
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'dim.Customer', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadDimCustomer @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.Customers),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- dim.Courier
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'dim.Courier', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadDimCourier @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.Couriers),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- dim.Restaurant
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'dim.Restaurant', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadDimRestaurant @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.Restaurants),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- dim.MenuItem
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'dim.MenuItem', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadDimMenuItem @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.MenuItems),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- fact.OrderLine
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'fact.OrderLine', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadFactOrderLine @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.OrderItems),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- fact.OrderDelivery
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'fact.OrderDelivery', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_LoadFactOrderDelivery @LoadDate, @RowsInserted OUTPUT,
            @RowsUpdated OUTPUT, @RowsRejected OUTPUT;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = (SELECT COUNT(*) FROM stg.Orders),
            RowsInserted = @RowsInserted, RowsUpdated = @RowsUpdated,
            RowsRejected = @RowsRejected
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;

    -- Checks
    INSERT etl.LoadLog (LoadDate, StepName, Status)
    VALUES (@LoadDate, N'Checks', N'Running');
    SET @LogID = SCOPE_IDENTITY();
    BEGIN TRY
        BEGIN TRANSACTION;
        EXEC etl.usp_CheckLoad @LoadDate;
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Succeeded',
            RowsRead = @RowsRead, RowsInserted = 0, RowsUpdated = 0,
            RowsRejected = (SELECT COUNT(*) FROM etl.RejectedRows WHERE LoadDate = @LoadDate)
        WHERE LogID = @LogID;
        COMMIT;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK;
        SET @Error = ERROR_MESSAGE();
        UPDATE etl.LoadLog
        SET FinishedAt = SYSDATETIME(), Status = N'Failed', ErrorMessage = @Error
        WHERE LogID = @LogID;
        THROW;
    END CATCH;
END;
GO

/*
COMMENTED SQL SERVER AGENT JOBS

USE msdb;
GO

-- GemoGoDW nightly
EXEC dbo.sp_add_job @job_name = N'GemoGoDW nightly';
EXEC dbo.sp_add_jobstep
    @job_name = N'GemoGoDW nightly',
    @step_name = N'Run GemoGoDW ETL',
    @subsystem = N'TSQL',
    @database_name = N'GemoGoDW',
    @command = N'DECLARE @LoadDate DATE = CONVERT(DATE, SYSDATETIME()); EXEC GemoGoDW.etl.usp_RunNightly @LoadDate = @LoadDate;',
    @retry_attempts = 2,
    @retry_interval = 10;
EXEC dbo.sp_add_schedule
    @schedule_name = N'GemoGoDW 02:00 daily',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 020000;
EXEC dbo.sp_attach_schedule
    @job_name = N'GemoGoDW nightly',
    @schedule_name = N'GemoGoDW 02:00 daily';
EXEC dbo.sp_add_jobserver @job_name = N'GemoGoDW nightly';

-- Configure Database Mail and create this SQL Server Agent operator with a valid e-mail address first.
-- EXEC dbo.sp_add_operator @name = N'GemoGoDW Operator', @enabled = 1,
--     @email_address = N'<group e-mail address>';
EXEC dbo.sp_add_notification
    @job_name = N'GemoGoDW nightly',
    @operator_name = N'GemoGoDW Operator',
    @notification_method = 1;

EXEC msdb.dbo.sp_add_job @job_name = N'GemoGoDW freshness';
EXEC msdb.dbo.sp_add_jobstep
    @job_name = N'GemoGoDW freshness',
    @step_name = N'Check last successful night',
    @subsystem = N'TSQL',
    @database_name = N'GemoGoDW',
    @command = N'
        IF NOT EXISTS (
            SELECT 1
            FROM GemoGoDW.etl.LoadLog
            WHERE StepName = N''Checks''
              AND Status = N''Succeeded''
              AND FinishedAt >= DATEADD(HOUR, -26, SYSDATETIME())
        )
            THROW 51000, ''GemoGoDW has not loaded successfully in the last 26 hours.'', 1;';
EXEC dbo.sp_add_schedule
    @schedule_name = N'GemoGoDW 07:00 freshness',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 070000;
EXEC dbo.sp_attach_schedule
    @job_name = N'GemoGoDW freshness',
    @schedule_name = N'GemoGoDW 07:00 freshness';
EXEC dbo.sp_add_jobserver @job_name = N'GemoGoDW freshness';
EXEC dbo.sp_add_notification
    @job_name = N'GemoGoDW freshness',
    @operator_name = N'GemoGoDW Operator',
    @notification_method = 1;
*/
