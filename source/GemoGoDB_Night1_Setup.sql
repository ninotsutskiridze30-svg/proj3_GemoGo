-- Appendix A setup: creates and populates GemoGoDB in the Night 1 state.
-- WARNING: this script drops and recreates GemoGoDB if it already exists.

USE master;
GO
IF DB_ID('GemoGoDB') IS NOT NULL
BEGIN
    ALTER DATABASE GemoGoDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE GemoGoDB;
END;
GO
CREATE DATABASE GemoGoDB;
GO
USE GemoGoDB;
GO
CREATE TABLE dbo.Cities (
    CityID INT          PRIMARY KEY,
    Name   NVARCHAR(50) NOT NULL,
    Region NVARCHAR(50) NOT NULL
);
CREATE TABLE dbo.Customers (
    CustomerID   INT           PRIMARY KEY,
    FullName     NVARCHAR(100) NOT NULL,
    Email        NVARCHAR(100) NULL,
    Phone        NVARCHAR(30)  NULL,
    CityID       INT           NOT NULL REFERENCES dbo.Cities (CityID),
    Segment      NVARCHAR(10)  NOT NULL,           -- Regular / VIP
    RegisteredAt DATETIME2(0)  NOT NULL
);
CREATE TABLE dbo.Restaurants (
    RestaurantID   INT           PRIMARY KEY,
    Name           NVARCHAR(100) NOT NULL,
    CuisineType    NVARCHAR(30)  NOT NULL,
    CityID         INT           NOT NULL REFERENCES dbo.Cities (CityID),
    CommissionRate DECIMAL(4,3)  NOT NULL,         -- 0.150 = 15% of food sales
    JoinedAt       DATE          NOT NULL,
    IsActive       BIT           NOT NULL
);
CREATE TABLE dbo.MenuItems (
    MenuItemID   INT           PRIMARY KEY,
    RestaurantID INT           NOT NULL REFERENCES dbo.Restaurants (RestaurantID),
    Name         NVARCHAR(100) NOT NULL,
    Category     NVARCHAR(30)  NOT NULL,
    Price        DECIMAL(8,2)  NOT NULL,           -- current menu price
    IsAvailable  BIT           NOT NULL DEFAULT 1
);
CREATE TABLE dbo.Couriers (
    CourierID   INT           PRIMARY KEY,
    FullName    NVARCHAR(100) NOT NULL,
    VehicleType NVARCHAR(10)  NOT NULL,            -- Bike / Scooter / Car
    CityID      INT           NOT NULL REFERENCES dbo.Cities (CityID),
    HiredAt     DATE          NOT NULL

);
CREATE TABLE dbo.Orders (
    OrderID       INT          PRIMARY KEY,
    CustomerID    INT          NOT NULL REFERENCES dbo.Customers (CustomerID),
    RestaurantID  INT          NOT NULL REFERENCES dbo.Restaurants (RestaurantID),
    CourierID     INT          NULL REFERENCES dbo.Couriers (CourierID),
    Status        NVARCHAR(12) NOT NULL,
    PlacedAt      DATETIME2(0) NOT NULL,
    AcceptedAt    DATETIME2(0) NULL,
    PickedUpAt    DATETIME2(0) NULL,
    DeliveredAt   DATETIME2(0) NULL,
    CancelledAt   DATETIME2(0) NULL,
    PaymentMethod NVARCHAR(10) NOT NULL,           -- Card / Cash
    PromoCode     NVARCHAR(20) NULL,
    IsScheduled   BIT          NOT NULL,           -- ordered for a later time
    DeliveryFee   DECIMAL(6,2) NOT NULL,
    TipAmount     DECIMAL(6,2) NOT NULL
);
CREATE TABLE dbo.OrderItems (
    OrderID        INT          NOT NULL REFERENCES dbo.Orders (OrderID),
    LineNumber     TINYINT      NOT NULL,
    MenuItemID     INT          NOT NULL REFERENCES dbo.MenuItems (MenuItemID),
    Quantity       INT          NOT NULL,
    UnitPrice      DECIMAL(8,2) NOT NULL,
    DiscountAmount DECIMAL(8,2) NOT NULL DEFAULT 0,
    PRIMARY KEY (OrderID, LineNumber)
);
CREATE TABLE dbo.Ratings (
    OrderID         INT          PRIMARY KEY REFERENCES dbo.Orders (OrderID),
    RestaurantStars TINYINT      NOT NULL,
    CourierStars    TINYINT      NULL,
    RatedAt         DATETIME2(0) NOT NULL
);
-- Written by the app on every change since 1 January 2026
CREATE TABLE dbo.ChangeLog (
    ChangeID   INT IDENTITY(1,1) PRIMARY KEY,
    TableName  SYSNAME       NOT NULL,
    RecordID   INT           NOT NULL,
    ColumnName SYSNAME       NOT NULL,
    OldValue   NVARCHAR(100) NULL,
    NewValue   NVARCHAR(100) NULL,
    ChangedAt  DATETIME2(0)  NOT NULL
);
GO

USE GemoGoDB;
GO
INSERT dbo.Cities (CityID, Name, Region) VALUES
(1, N'Tbilisi', N'Tbilisi'),
(2, N'Batumi', N'Adjara'),
(3, N'Kutaisi', N'Imereti'),
(4, N'Rustavi', N'Kvemo Kartli');


INSERT dbo.Customers (CustomerID, FullName, Email, Phone,
                       CityID, Segment, RegisteredAt) VALUES
(1, N'Nino Beridze', N'nino@gemo.ge', N'599123445',
    2, N'VIP', '2025-03-02 10:15'),
(2, N'Giorgi Lomidze', N'giorgi@gemo.ge', N'+995 577 22 33 44',
    1, N'Regular', '2025-05-14 18:40'),
(3, N'Ana Kapanadze', NULL, N'555-10-20-30',
    3, N'Regular', '2025-07-01 12:05'),
(4, N'Levan Tsereteli', N'levan@gemo.ge', N'598001122',
    1, N'VIP', '2025-01-20 09:30'),
(5, N'Mariam Gelashvili', N'mariam@gemo.ge', N'591112233',
    1, N'Regular', '2025-09-09 21:10'),
(6, N'Davit Maisuradze', N'davit@gemo.ge', N'593334455',
    4, N'Regular', '2026-02-11 14:00'),
(7, N'Tamar Gogua', N'tamar@gemo.ge', N'595556677',
    2, N'Regular', '2026-03-01 11:20'),
(8, N'nino beridze', N'nino.b@gmail.com', N'599123445',
    2, N'Regular', '2026-06-20 08:55');

INSERT dbo.Restaurants (RestaurantID, Name, CuisineType, CityID,
                         CommissionRate, JoinedAt, IsActive) VALUES
(1, N'Khinkali House', N'Georgian', 1, 0.150, '2024-11-01', 1),
(2, N'Pizza Roma', N'Italian', 1, 0.180, '2025-02-01', 1),
(3, N'Sushi Wave', N'Japanese', 2, 0.200, '2025-06-15', 1),
(4, N'Adjarian Corner', N'georgian', 2, 0.150, '2025-04-10', 1),
(5, N'Burger Lab', N'American', 3, 0.170, '2025-08-01', 1),
(6, N'Green Bowl', N'Healthy', 1, 0.160, '2026-01-15', 0);

INSERT dbo.MenuItems (MenuItemID, RestaurantID, Name, Category, Price) VALUES
(1, 1, N'Khinkali (10 pcs)', N'Main', 15.00),
(2, 1, N'Mtsvadi', N'Main', 18.00),
(3, 1, N'Lemonade', N'Drinks', 4.00),
(4, 2, N'Margherita', N'Pizza', 20.00),
(5, 2, N'Pepperoni', N'Pizza', 24.00),
(6, 2, N'Tiramisu', N'Dessert', 9.00),
(7, 3, N'Salmon Roll', N'Sushi', 22.00),
(8, 3, N'Miso Soup', N'Soup', 8.00),
(9, 4, N'Adjarian Khachapuri', N'Main', 16.00),
(10, 4, N'Lobiani', N'main', 9.00),
(11, 5, N'Classic Burger', N'Burgers', 19.00),
(12, 5, N'Fries', N'Sides', 6.00),
(13, 6, N'Quinoa Bowl', N'Bowls', 17.00),
(14, 6, N'Smoothie', N'Drinks', 8.50);

INSERT dbo.Couriers (CourierID, FullName, VehicleType, CityID, HiredAt) VALUES
(1, N'Saba Kvaratskhelia', N'Car', 1, '2025-03-01'),
(2, N'Lika Jgenti', N'Scooter', 1, '2025-06-10'),
(3, N'Irakli Chikviladze', N'Bike', 2, '2025-05-05'),
(4, N'Eka Dolidze', N'Car', 2, '2025-09-01'),
(5, N'Luka Abashidze', N'Bike', 3, '2026-01-10');

INSERT dbo.Orders (OrderID, CustomerID, RestaurantID, CourierID, Status,
    PlacedAt, AcceptedAt, PickedUpAt, DeliveredAt, CancelledAt,
    PaymentMethod, PromoCode, IsScheduled, DeliveryFee, TipAmount) VALUES

(5001, 1, 1, 1, N'Delivered',
    '2026-01-15 19:05', '2026-01-15 19:08', '2026-01-15 19:25',
    '2026-01-15 19:43', NULL,
    N'Card', NULL, 0, 4.00, 2.00),
(5002, 2, 2, 2, N'Delivered',
    '2026-01-16 13:10', '2026-01-16 13:12', '2026-01-16 13:28',
    '2026-01-16 13:41', NULL,
    N'Cash', NULL, 0, 4.00, 0.00),
(5003, 4, 1, 1, N'Delivered',
    '2026-02-14 20:30', '2026-02-14 20:34', '2026-02-14 20:52',
    '2026-02-14 21:10', NULL,
    N'Card', N'LOVE10', 0, 4.00, 3.00),
(5004, 3, 5, 5, N'Delivered',
    '2026-02-20 18:00', '2026-02-20 18:05', '2026-02-20 18:25',
    '2026-02-20 18:45', NULL,
    N'Cash', NULL, 0, 3.50, 0.00),
(5005, 5, 2, NULL, N'Cancelled',
    '2026-03-03 12:00', NULL, NULL,
    NULL, '2026-03-03 12:04',
    N'Card', NULL, 0, 4.00, 0.00),
(5006, 1, 2, 1, N'Delivered',
    '2026-03-15 19:40', '2026-03-15 19:43', '2026-03-15 19:59',
    '2026-03-15 20:15', NULL,
    N'Card', NULL, 0, 4.00, 2.00),
(5007, 6, 1, 2, N'Delivered',
    '2026-04-09 14:00', '2026-04-09 14:02', '2026-04-09 14:15',
    '2026-04-09 14:30', NULL,
    N'Card', NULL, 0, 4.00, 1.00),
(5008, 4, 6, 2, N'Delivered',
    '2026-04-12 13:30', '2026-04-12 13:33', '2026-04-12 13:47',
    '2026-04-12 13:59', NULL,
    N'Card', NULL, 0, 4.00, 0.00),
(5009, 2, 1, 1, N'Cancelled',
    '2026-04-20 20:00', '2026-04-20 20:03', NULL,
    NULL, '2026-04-20 20:12',
    N'Cash', NULL, 0, 4.00, 0.00),
(5010, 7, 3, 3, N'Delivered',
    '2026-05-02 19:00', '2026-05-02 19:04', '2026-05-02 19:24',
    '2026-05-02 19:44', NULL,
    N'Card', N'SUSHI15', 0, 5.00, 2.00),
(5011, 1, 1, 1, N'Delivered',
    '2026-05-26 18:20', '2026-05-26 18:23', '2026-05-26 18:41',
    '2026-05-26 18:59', NULL,
    N'Card', NULL, 1, 4.00, 2.00),
(5012, 5, 2, 2, N'Delivered',
    '2026-05-30 21:00', '2026-05-30 21:02', '2026-05-30 21:16',
    '2026-05-30 21:28', NULL,
    N'Cash', NULL, 0, 4.00, 0.00),
(5013, 4, 1, 1, N'Delivered',
    '2026-06-05 19:15', '2026-06-05 19:18', '2026-06-05 19:33',
    '2026-06-05 19:44', NULL,
    N'Card', NULL, 0, 4.00, 2.00),
(5014, 1, 3, 3, N'Delivered',
    '2026-06-20 20:10', '2026-06-20 20:15', '2026-06-20 20:36',
    '2026-06-20 20:57', NULL,
    N'Card', NULL, 0, 5.00, 3.00),

(5015, 8, 4, 4, N'Delivered',
    '2026-06-25 13:00', '2026-06-25 13:03', '2026-06-25 13:20',
    '2026-06-25 13:33', NULL,
    N'Cash', NULL, 0, 4.50, 0.00),
(5016, 3, 5, 5, N'Delivered',
    '2026-07-04 19:30', '2026-07-04 19:34', '2026-07-04 19:53',
    '2026-07-04 20:11', NULL,
    N'Card', NULL, 0, 3.50, 1.00),
(5017, 2, 2, 1, N'Delivered',
    '2026-07-10 20:00', '2026-07-10 20:03', '2026-07-10 20:19',
    '2026-07-10 20:33', NULL,
    N'Card', N'PIZZA20', 0, 4.00, 2.00),
(5018, 6, 1, 2, N'Delivered',
    '2026-07-18 12:45', '2026-07-18 12:47', '2026-07-18 12:59',
    '2026-07-18 13:12', NULL,
    N'Cash', NULL, 1, 4.00, 0.00),
(5019, 7, 4, 4, N'Delivered',
    '2026-08-02 14:20', '2026-08-02 14:23', '2026-08-02 14:38',
    '2026-08-02 14:50', NULL,
    N'Card', NULL, 0, 4.50, 1.50),
(5020, 5, 2, 2, N'Delivered',
    '2026-08-15 19:00', '2026-08-15 19:02', '2026-08-15 19:17',
    '2026-08-15 19:30', NULL,
    N'Card', NULL, 0, 4.00, 1.00),
(5021, 1, 4, 3, N'Delivered',
    '2026-08-28 13:30', '2026-08-28 13:34', '2026-08-28 13:52',
    '2026-08-28 14:08', NULL,
    N'Card', NULL, 0, 4.50, 2.00),
(5022, 4, 6, NULL, N'Cancelled',
    '2026-09-05 18:00', NULL, NULL,
    NULL, '2026-09-05 18:06',
    N'Card', NULL, 0, 4.00, 0.00),
(5023, 2, 1, 1, N'Delivered',
    '2026-09-12 20:40', '2026-09-12 20:43', '2026-09-12 21:00',
    '2026-09-12 21:14', NULL,
    N'Cash', NULL, 0, 4.00, 0.00),
(5024, 8, 3, 4, N'Delivered',
    '2026-09-20 19:50', '2026-09-20 19:54', '2026-09-20 20:15',
    '2026-09-20 20:33', NULL,
    N'Card', NULL, 0, 5.00, 2.00),
(5025, 6, 1, 2, N'Delivered',
    '2026-10-01 13:15', '2026-10-01 13:17', '2026-10-01 13:31',
    '2026-10-01 13:44', NULL,
    N'Card', NULL, 0, 4.00, 1.00),
(5026, 3, 5, 5, N'Delivered',
    '2026-10-05 18:30', '2026-10-05 18:34', '2026-10-05 18:54',
    NULL, NULL,
    N'Cash', NULL, 0, 3.50, 0.00),
(5027, 4, 2, 1, N'Delivered',
    '2026-10-08 20:00', '2026-10-08 20:03', '2026-10-08 20:20',
    '2026-10-08 20:15', NULL,
    N'Card', NULL, 0, 4.00, 2.00),
(5028, 7, 3, 3, N'PickedUp',
    '2026-10-10 21:00', '2026-10-10 21:03', '2026-10-10 21:22',
    NULL, NULL,
    N'Card', NULL, 0, 5.00, 0.00),

(5029, 1, 3, 3, N'Accepted',
    '2026-10-10 21:05', '2026-10-10 21:07', NULL,
    NULL, NULL,
    N'Card', NULL, 0, 5.00, 0.00),
(5030, 5, 2, NULL, N'Placed',
    '2026-10-10 21:10', NULL, NULL,
    NULL, NULL,
    N'Card', NULL, 1, 4.00, 0.00);

INSERT dbo.OrderItems (OrderID, LineNumber, MenuItemID, Quantity,
                        UnitPrice, DiscountAmount) VALUES
(5001, 1, 1, 2, 15.00, 0.00),
(5001, 2, 3, 2, 4.00, 0.00),
(5002, 1, 4, 1, 18.00, 0.00),
(5002, 2, 6, 1, 9.00, 0.00),
(5003, 1, 2, 2, 18.00, 3.60),
(5004, 1, 11, 1, 19.00, 0.00),
(5004, 2, 12, 2, 6.00, 0.00),
(5005, 1, 5, 1, 24.00, 0.00),
(5006, 1, 4, 2, 18.00, 0.00),
(5006, 2, 6, 1, 9.00, 0.00),
(5007, 1, 1, 1, 15.00, 0.00),
(5007, 2, 2, 1, 18.00, 0.00),
(5007, 3, 3, 1, 4.00, 0.00),
(5008, 1, 13, 2, 17.00, 0.00),
(5008, 2, 14, 2, 8.50, 0.00),
(5009, 1, 2, 1, 18.00, 0.00),
(5010, 1, 7, 2, 22.00, 6.60),
(5010, 2, 8, 1, 8.00, 0.00),
(5011, 1, 1, 3, 15.00, 0.00),
(5012, 1, 5, 2, 24.00, 0.00),
(5013, 1, 2, 1, 18.00, 0.00),
(5013, 2, 3, 1, 4.00, 0.00),
(5014, 1, 7, 1, 22.00, 0.00),
(5014, 2, 8, 2, 8.00, 0.00),
(5015, 1, 9, 1, 16.00, 0.00),
(5015, 2, 10, 2, 9.00, 0.00),
(5016, 1, 11, 2, 19.00, 0.00),
(5016, 2, 12, 1, 6.00, 0.00),
(5017, 1, 5, 1, 24.00, 4.80),
(5017, 2, 6, 1, 9.00, 0.00),
(5018, 1, 1, 2, 15.00, 0.00),
(5019, 1, 9, 2, 16.00, 0.00),
(5020, 1, 4, 2, 20.00, 0.00),
(5021, 1, 9, 1, 16.00, 0.00),
(5021, 2, 10, 1, 9.00, 0.00),
(5022, 1, 13, 1, 17.00, 0.00),
(5023, 1, 2, 2, 18.00, 0.00),
(5023, 2, 3, 2, 4.00, 0.00),
(5023, 3, 1, 0, 15.00, 0.00),
(5024, 1, 7, 1, 22.00, 0.00),
(5025, 1, 1, 1, 15.00, 0.00),
(5025, 2, 3, 1, 4.00, 0.00),
(5026, 1, 11, 1, 19.00, 0.00),
(5027, 1, 4, 1, 20.00, 0.00),
(5027, 2, 5, 1, 24.00, 0.00),

(5028, 1, 8, 1, 8.00, 0.00),
(5029, 1, 7, 1, 22.00, 0.00),
(5030, 1, 6, 2, 9.00, 0.00);

INSERT dbo.Ratings (OrderID, RestaurantStars, CourierStars, RatedAt) VALUES
(5001, 5, 5, '2026-01-15 20:43'),
(5002, 4, 4, '2026-01-16 14:41'),
(5003, 5, 4, '2026-02-14 22:10'),
(5006, 4, 5, '2026-03-15 21:15'),
(5007, 5, 5, '2026-04-09 15:30'),
(5010, 3, 4, '2026-05-02 20:44'),
(5011, 5, 5, '2026-05-26 19:59'),
(5014, 4, 3, '2026-06-20 21:57'),
(5016, 2, 4, '2026-07-04 21:11'),
(5017, 4, 5, '2026-07-10 21:33'),
(5019, 6, 5, '2026-08-02 15:50'),
(5020, 5, 5, '2026-08-15 20:30'),
(5021, 4, 4, '2026-08-28 15:08'),
(5024, 3, 3, '2026-09-20 21:33'),
(5025, 5, 4, '2026-10-01 14:44');

INSERT dbo.ChangeLog (TableName, RecordID, ColumnName,
                       OldValue, NewValue, ChangedAt) VALUES
(N'Customers', 5, N'Email',
    N'mariam@mail.ge', N'mariam@gemo.ge', '2026-03-20 10:00'),
(N'Customers', 4, N'Segment',
    N'Regular', N'VIP', '2026-04-01 00:00'),
(N'Customers', 1, N'Segment',
    N'Regular', N'VIP', '2026-05-01 00:00'),
(N'Couriers', 1, N'VehicleType',
    N'Bike', N'Car', '2026-06-01 08:00'),
(N'Customers', 1, N'CityID',
    N'1', N'2', '2026-06-10 09:12'),
(N'Restaurants', 2, N'CommissionRate',
    N'0.150', N'0.180', '2026-07-01 00:00'),
(N'MenuItems', 4, N'Price',
    N'18.00', N'20.00', '2026-08-01 00:00'),
(N'Restaurants', 6, N'IsActive',
    N'1', N'0', '2026-09-30 23:00');
GO
