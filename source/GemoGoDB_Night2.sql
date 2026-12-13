-- GemoGoDB_Night2.sql
-- Run once after Night 1 has been loaded.

USE GemoGoDB;
GO

UPDATE dbo.Orders
SET Status = N'Delivered',
    DeliveredAt = '2026-10-10 21:41'
WHERE OrderID = 5028;

UPDATE dbo.Orders
SET Status = N'Delivered',
    PickedUpAt = '2026-10-10 21:27',
    DeliveredAt = '2026-10-10 21:49'
WHERE OrderID = 5029;

UPDATE dbo.Orders
SET Status = N'Cancelled',
    CourierID = 2,
    AcceptedAt = '2026-10-11 11:00',
    CancelledAt = '2026-10-11 11:20'
WHERE OrderID = 5030;

INSERT dbo.Ratings (OrderID, RestaurantStars, CourierStars, RatedAt)
VALUES
    (5028, 5, 5, '2026-10-11 09:00'),
    (5029, 4, NULL, '2026-10-11 10:30');

UPDATE dbo.Customers
SET Segment = N'VIP'
WHERE CustomerID = 5;

UPDATE dbo.MenuItems
SET Price = 17.00
WHERE MenuItemID = 9;

UPDATE dbo.Couriers
SET VehicleType = N'Car'
WHERE CourierID = 2;

INSERT dbo.ChangeLog
    (TableName, RecordID, ColumnName, OldValue, NewValue, ChangedAt)
VALUES
    (N'Customers', 5, N'Segment', N'Regular', N'VIP', '2026-10-11 00:00'),
    (N'MenuItems', 9, N'Price', N'16.00', N'17.00', '2026-10-11 00:00'),
    (N'Couriers', 2, N'VehicleType', N'Scooter', N'Car', '2026-10-11 08:00');

INSERT dbo.Customers
    (CustomerID, FullName, Email, Phone, CityID, Segment, RegisteredAt)
VALUES
    (9, N'Giga Beridze', N'giga@gemo.ge', N'599778899', 4, N'Regular',
     '2026-10-11 10:00');

INSERT dbo.Orders
    (OrderID, CustomerID, RestaurantID, CourierID, Status,
     PlacedAt, AcceptedAt, PickedUpAt, DeliveredAt, CancelledAt,
     PaymentMethod, PromoCode, IsScheduled, DeliveryFee, TipAmount)
VALUES
    (5031, 9, 1, 2, N'Delivered',
     '2026-10-11 13:00', '2026-10-11 13:03', '2026-10-11 13:18',
     '2026-10-11 13:41', NULL,
     N'Card', NULL, 0, 4.00, 1.00),
    (5032, 5, 4, 4, N'Delivered',
     '2026-10-11 19:20', '2026-10-11 19:23', '2026-10-11 19:40',
     '2026-10-11 19:55', NULL,
     N'Card', N'AUTUMN10', 0, 4.50, -2.00),
    (5033, 2, 2, NULL, N'Placed',
     '2026-10-11 23:50', NULL, NULL,
     NULL, NULL,
     N'Cash', NULL, 0, 4.00, 0.00);

INSERT dbo.OrderItems
    (OrderID, LineNumber, MenuItemID, Quantity, UnitPrice, DiscountAmount)
VALUES
    (5031, 1, 1, 2, 15.00, 0.00),
    (5031, 2, 3, 1, 4.00, 0.00),
    (5032, 1, 9, 2, 17.00, 3.40),
    (5032, 2, 10, 1, 9.00, 0.00),
    (5033, 1, 4, 1, 20.00, 0.00);
GO
