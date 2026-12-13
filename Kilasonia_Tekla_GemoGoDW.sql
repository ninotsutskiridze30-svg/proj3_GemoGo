-- Group members:
-- Tekla Kilasonia
-- Anano Kutchava
-- Nino Tsutskiridze

-- GemoGo Project 2 — GemoGoDW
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
-- RESEED 0 as in Lab 7. Rows inserted with IDENTITY_INSERT do not count as inserted rows, so on this
-- fresh table the first real row gets exactly the reseed value: key 0 (tested). That is fine: only
-- negative keys are special rows, and 0 is an ordinary surrogate key. (Same for the three tables below.)
DBCC CHECKIDENT ('dim.Customer', RESEED, 0);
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
DBCC CHECKIDENT ('dim.Courier', RESEED, 0);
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
DBCC CHECKIDENT ('dim.Restaurant', RESEED, 0);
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
DBCC CHECKIDENT ('dim.MenuItem', RESEED, 0);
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
