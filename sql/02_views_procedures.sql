-- 2/3. Analytical views (used by the AI agent and Power BI) and stored procedures.

USE BikeStore;
GO

CREATE VIEW vw_StoreSalesSummary AS
SELECT s.StoreID, s.StoreName, s.City, s.State,
    COUNT(DISTINCT o.OrderID) AS TotalOrders,
    COUNT(DISTINCT o.CustomerID) AS UniqueCustomers,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS TotalRevenue,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(COUNT(DISTINCT o.OrderID), 0), 2) AS AOV,
    MAX(o.OrderDate) AS LastOrderDate
FROM Stores s
LEFT JOIN Orders o ON s.StoreID = o.StoreID
LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
GROUP BY s.StoreID, s.StoreName, s.City, s.State;
GO

CREATE VIEW vw_TopSellingProducts AS
SELECT p.ProductID, p.ProductName, b.BrandName, c.CategoryName,
    SUM(oi.Quantity) AS TotalQuantitySold,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS TotalRevenue,
    ROUND(AVG(oi.ListPrice * (1 - oi.Discount)), 2) AS AvgSellingPrice
FROM Products p
LEFT JOIN Brands b ON p.BrandID = b.BrandID
LEFT JOIN Categories c ON p.CategoryID = c.CategoryID
LEFT JOIN OrderItems oi ON p.ProductID = oi.ProductID
GROUP BY p.ProductID, p.ProductName, b.BrandName, c.CategoryName;
GO

CREATE VIEW vw_InventoryStatus AS
SELECT s.StoreID, s.StoreName, s.City, p.ProductID, p.ProductName, c.CategoryName,
    st.Quantity AS CurrentStock,
    CASE WHEN st.Quantity IS NULL THEN 'NO DATA'
         WHEN st.Quantity <= 5 THEN 'CRITICAL' WHEN st.Quantity <= 15 THEN 'LOW'
         WHEN st.Quantity <= 30 THEN 'MEDIUM' ELSE 'ADEQUATE' END AS StockLevel,
    p.ListPrice
FROM Stores s
CROSS JOIN Products p
LEFT JOIN Categories c ON p.CategoryID = c.CategoryID
LEFT JOIN Stocks st ON s.StoreID = st.StoreID AND p.ProductID = st.ProductID;
GO

CREATE VIEW vw_StaffPerformance AS
SELECT st.StaffID, st.FirstName + ' ' + st.LastName AS StaffName, st.Email, st.Phone, str.StoreName,
    COUNT(DISTINCT o.OrderID) AS TotalOrders,
    COUNT(DISTINCT o.CustomerID) AS UniqueCustomers,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS TotalRevenue,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(COUNT(DISTINCT o.OrderID), 0), 2) AS AvgOrderValue,
    MAX(o.OrderDate) AS LastSaleDate
FROM Staff st
LEFT JOIN Stores str ON st.StoreID = str.StoreID
LEFT JOIN Orders o ON st.StaffID = o.StaffID
LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
GROUP BY st.StaffID, st.FirstName, st.LastName, st.Email, st.Phone, str.StoreName;
GO

CREATE VIEW vw_RegionalTrends AS
SELECT s.State, s.City,
    COUNT(DISTINCT s.StoreID) AS StoreCount,
    COUNT(DISTINCT o.OrderID) AS TotalOrders,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS TotalRevenue,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(COUNT(DISTINCT o.OrderID), 0), 2) AS AvgOrderValue,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(COUNT(DISTINCT s.StoreID), 0), 2) AS RevenuePerStore
FROM Stores s
LEFT JOIN Orders o ON s.StoreID = o.StoreID
LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
GROUP BY s.State, s.City;
GO

CREATE VIEW vw_SalesByCategory AS
SELECT c.CategoryID, c.CategoryName,
    COUNT(DISTINCT p.ProductID) AS ProductCount,
    SUM(oi.Quantity) AS TotalUnitsSold,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS TotalRevenue,
    ROUND(SUM(oi.Quantity * oi.ListPrice * oi.Discount), 2) AS TotalDiscounts,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(SUM(oi.Quantity * oi.ListPrice), 0) * 100, 2) AS NetOfDiscountPercent,
    COUNT(DISTINCT o.OrderID) AS TotalOrders
FROM Categories c
LEFT JOIN Products p ON c.CategoryID = p.CategoryID
LEFT JOIN OrderItems oi ON p.ProductID = oi.ProductID
LEFT JOIN Orders o ON oi.OrderID = o.OrderID
GROUP BY c.CategoryID, c.CategoryName;
GO

CREATE VIEW vw_CustomerProfile AS
SELECT c.CustomerID, c.FirstName + ' ' + c.LastName AS CustomerName, c.Email, c.Phone, c.City, c.State,
    COUNT(DISTINCT o.OrderID) AS TotalOrders,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS LifetimeValue,
    ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)) / NULLIF(COUNT(DISTINCT o.OrderID), 0), 2) AS AvgOrderValue,
    MIN(o.OrderDate) AS FirstOrderDate, MAX(o.OrderDate) AS LastOrderDate,
    DATEDIFF(DAY, MIN(o.OrderDate), MAX(o.OrderDate)) AS CustomerLifespanDays
FROM Customers c
LEFT JOIN Orders o ON c.CustomerID = o.CustomerID
LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
GROUP BY c.CustomerID, c.FirstName, c.LastName, c.Email, c.Phone, c.City, c.State;
GO


CREATE PROCEDURE sp_TransferStagingToProduction
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM OrderItems;
        DELETE FROM Orders;
        DELETE FROM Stocks;
        DELETE FROM Staff;
        DELETE FROM Products;
        DELETE FROM Customers;
        DELETE FROM Stores;
        DELETE FROM Categories;
        DELETE FROM Brands;

        INSERT INTO Brands (BrandID, BrandName)
        SELECT TRY_CAST(BrandID AS INT), BrandName
        FROM stg_Brands WHERE TRY_CAST(BrandID AS INT) IS NOT NULL;

        INSERT INTO Categories (CategoryID, CategoryName)
        SELECT TRY_CAST(CategoryID AS INT), CategoryName
        FROM stg_Categories WHERE TRY_CAST(CategoryID AS INT) IS NOT NULL;

        INSERT INTO Products (ProductID, ProductName, BrandID, CategoryID, ModelYear, ListPrice)
        SELECT TRY_CAST(ProductID AS INT), ProductName, TRY_CAST(BrandID AS INT),
               TRY_CAST(CategoryID AS INT), TRY_CAST(ModelYear AS INT), TRY_CAST(ListPrice AS DECIMAL(10,2))
        FROM stg_Products WHERE TRY_CAST(ProductID AS INT) IS NOT NULL;

        INSERT INTO Stores (StoreID, StoreName, Phone, Email, Street, City, State, ZipCode)
        SELECT TRY_CAST(StoreID AS INT), StoreName, Phone, Email, Street, City, State, ZipCode
        FROM stg_Stores WHERE TRY_CAST(StoreID AS INT) IS NOT NULL;

        INSERT INTO Customers (CustomerID, FirstName, LastName, Phone, Email, Street, City, State, ZipCode)
        SELECT TRY_CAST(CustomerID AS INT), FirstName, LastName, Phone, Email, Street, City, State, ZipCode
        FROM stg_Customers WHERE TRY_CAST(CustomerID AS INT) IS NOT NULL;

        INSERT INTO Staff (StaffID, FirstName, LastName, Email, Phone, Active, StoreID, ManagerID)
        SELECT TRY_CAST(StaffID AS INT), FirstName, LastName, Email, Phone,
               CASE WHEN UPPER(Active) IN ('TRUE','1') THEN 1 ELSE 0 END,
               TRY_CAST(StoreID AS INT), TRY_CAST(ManagerID AS INT)
        FROM stg_Staff WHERE TRY_CAST(StaffID AS INT) IS NOT NULL;

        INSERT INTO Orders (OrderID, CustomerID, OrderStatus, OrderDate, RequiredDate, ShippedDate, StoreID, StaffID)
        SELECT TRY_CAST(OrderID AS INT), TRY_CAST(CustomerID AS INT), TRY_CAST(OrderStatus AS TINYINT),
               TRY_CONVERT(DATE, OrderDate, 23), TRY_CONVERT(DATE, RequiredDate, 23),
               TRY_CONVERT(DATE, ShippedDate, 23), TRY_CAST(StoreID AS INT), TRY_CAST(StaffID AS INT)
        FROM stg_Orders WHERE TRY_CAST(OrderID AS INT) IS NOT NULL
              AND TRY_CONVERT(DATE, OrderDate, 23) IS NOT NULL;

        INSERT INTO OrderItems (OrderID, ItemNumber, ProductID, Quantity, ListPrice, Discount)
        SELECT TRY_CAST(OrderID AS INT), TRY_CAST(ItemNumber AS INT), TRY_CAST(ProductID AS INT),
               TRY_CAST(Quantity AS INT), TRY_CAST(ListPrice AS DECIMAL(10,2)), TRY_CAST(Discount AS DECIMAL(5,2))
        FROM stg_OrderItems WHERE TRY_CAST(OrderID AS INT) IS NOT NULL;

        INSERT INTO Stocks (StoreID, ProductID, Quantity)
        SELECT TRY_CAST(StoreID AS INT), TRY_CAST(ProductID AS INT), TRY_CAST(Quantity AS INT)
        FROM stg_Stocks WHERE TRY_CAST(StoreID AS INT) IS NOT NULL AND TRY_CAST(ProductID AS INT) IS NOT NULL;

        INSERT INTO DataLoadAudit (TableName, LoadedRows, Status)
        SELECT 'Brands', COUNT(*), 'SUCCESS' FROM Brands
        UNION ALL SELECT 'Categories', COUNT(*), 'SUCCESS' FROM Categories
        UNION ALL SELECT 'Products', COUNT(*), 'SUCCESS' FROM Products
        UNION ALL SELECT 'Stores', COUNT(*), 'SUCCESS' FROM Stores
        UNION ALL SELECT 'Customers', COUNT(*), 'SUCCESS' FROM Customers
        UNION ALL SELECT 'Staff', COUNT(*), 'SUCCESS' FROM Staff
        UNION ALL SELECT 'Orders', COUNT(*), 'SUCCESS' FROM Orders
        UNION ALL SELECT 'OrderItems', COUNT(*), 'SUCCESS' FROM OrderItems
        UNION ALL SELECT 'Stocks', COUNT(*), 'SUCCESS' FROM Stocks;
        COMMIT TRANSACTION;
        PRINT 'Transfer to production completed successfully.';
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        INSERT INTO StagingLoadErrors (TableName, ErrorMessage) VALUES ('sp_TransferStagingToProduction', ERROR_MESSAGE());
        PRINT 'Error: ' + ERROR_MESSAGE();
    END CATCH
END
GO

CREATE PROCEDURE sp_GetStoreKPI @StoreID INT
AS BEGIN SELECT * FROM vw_StoreSalesSummary WHERE StoreID = @StoreID; END
GO

CREATE PROCEDURE sp_GenerateRestockList @StoreID INT = NULL
AS BEGIN
    SELECT StoreID, StoreName, ProductID, ProductName, CategoryName, CurrentStock, StockLevel
    FROM vw_InventoryStatus
    WHERE StockLevel IN ('CRITICAL', 'LOW') AND (@StoreID IS NULL OR StoreID = @StoreID);
END
GO

CREATE PROCEDURE sp_CompareSalesYearOverYear @Year1 INT, @Year2 INT
AS BEGIN
    SELECT YEAR(o.OrderDate) AS OrderYear, MONTH(o.OrderDate) AS OrderMonth,
        COUNT(DISTINCT o.OrderID) AS OrderCount,
        ROUND(SUM((oi.Quantity * oi.ListPrice) * (1 - oi.Discount)), 2) AS Revenue
    FROM Orders o
    LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
    WHERE YEAR(o.OrderDate) IN (@Year1, @Year2)
    GROUP BY YEAR(o.OrderDate), MONTH(o.OrderDate)
    ORDER BY OrderYear, OrderMonth;
END
GO

CREATE PROCEDURE sp_GetCustomerProfile @CustomerID INT
AS BEGIN SELECT * FROM vw_CustomerProfile WHERE CustomerID = @CustomerID; END
GO
