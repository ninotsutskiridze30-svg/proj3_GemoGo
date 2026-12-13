USE GemoGoDW;
GO

-- C1. Row counts
SELECT 'dim.Customer' AS TableName, COUNT(*) AS Rows
FROM dim.Customer WHERE CustomerKey > 0
UNION ALL
SELECT 'dim.Courier', COUNT(*) FROM dim.Courier WHERE CourierKey > 0
UNION ALL
SELECT 'fact.OrderLine', COUNT(*) FROM fact.OrderLine
UNION ALL
SELECT 'fact.OrderDelivery', COUNT(*) FROM fact.OrderDelivery;

-- C2. Money
SELECT SUM(GrossAmount) AS Gross,
       SUM(DiscountAmount) AS Discount,
       SUM(NetAmount) AS Net
FROM fact.OrderLine;

SELECT SUM(DeliveryFee) AS Fees,
       SUM(TipAmount) AS Tips
FROM fact.OrderDelivery;

-- C3. Orders by status
SELECT OrderStatus, COUNT(*) AS Orders
FROM fact.OrderDelivery
GROUP BY OrderStatus
ORDER BY OrderStatus;

-- C4. Open and changed orders
SELECT OrderID, OrderStatus, PlacedDateKey, AcceptedDateKey,
       PickedUpDateKey, DeliveredDateKey, CancelledDateKey,
       CourierKey, MinutesToDeliver, RestaurantStars, CourierStars,
       IsSuspicious
FROM fact.OrderDelivery
WHERE OrderID >= 5026
ORDER BY OrderID;

-- C5. As-it-was customer and courier versions
SELECT f.OrderID, c.CustomerID, c.City, c.Segment,
       k.CourierID, k.VehicleType
FROM fact.OrderDelivery f
JOIN dim.Customer c ON c.CustomerKey = f.CustomerKey
JOIN dim.Courier k ON k.CourierKey = f.CourierKey
WHERE f.OrderID IN (5001, 5003, 5006, 5011, 5013, 5014,
                    5020, 5025, 5031, 5032)
ORDER BY f.OrderID;

-- C6. Pipeline log and data-quality decisions
SELECT * FROM etl.LoadLog ORDER BY LogID;
SELECT * FROM etl.RejectedRows ORDER BY RejectID;
