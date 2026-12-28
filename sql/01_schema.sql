-- 1/3. Database, staging tables, production tables, indexes.
-- WARNING: drops and recreates every BikeStore object, so existing data is lost.

IF DB_ID('BikeStore') IS NULL
    CREATE DATABASE BikeStore;
GO

USE BikeStore;
GO

DROP VIEW IF EXISTS dbo.vw_StoreSalesSummary, dbo.vw_TopSellingProducts, dbo.vw_InventoryStatus,
    dbo.vw_StaffPerformance, dbo.vw_RegionalTrends, dbo.vw_SalesByCategory, dbo.vw_CustomerProfile;
GO
DROP PROCEDURE IF EXISTS dbo.sp_TransferStagingToProduction, dbo.sp_GetStoreKPI,
    dbo.sp_GenerateRestockList, dbo.sp_CompareSalesYearOverYear, dbo.sp_GetCustomerProfile;
GO
DROP TABLE IF EXISTS dbo.OrderItems, dbo.Orders, dbo.Stocks, dbo.Staff, dbo.Customers,
    dbo.Products, dbo.Stores, dbo.Categories, dbo.Brands, dbo.DataLoadAudit, dbo.StagingLoadErrors;
GO
DROP TABLE IF EXISTS dbo.stg_OrderItems, dbo.stg_Orders, dbo.stg_Stocks, dbo.stg_Staff,
    dbo.stg_Customers, dbo.stg_Products, dbo.stg_Stores, dbo.stg_Categories, dbo.stg_Brands;
GO

-- Staging: everything is text, so a bad row never breaks the load
CREATE TABLE stg_Brands (BrandID NVARCHAR(50), BrandName NVARCHAR(500));

CREATE TABLE stg_Categories (CategoryID NVARCHAR(50), CategoryName NVARCHAR(500));

CREATE TABLE stg_Products (
    ProductID NVARCHAR(50), ProductName NVARCHAR(500), BrandID NVARCHAR(50),
    CategoryID NVARCHAR(50), ModelYear NVARCHAR(50), ListPrice NVARCHAR(50)
);

CREATE TABLE stg_Stores (
    StoreID NVARCHAR(50), StoreName NVARCHAR(500), Phone NVARCHAR(50), Email NVARCHAR(500),
    Street NVARCHAR(500), City NVARCHAR(500), State NVARCHAR(500), ZipCode NVARCHAR(50)
);

CREATE TABLE stg_Customers (
    CustomerID NVARCHAR(50), FirstName NVARCHAR(500), LastName NVARCHAR(500), Phone NVARCHAR(50),
    Email NVARCHAR(500), Street NVARCHAR(500), City NVARCHAR(500), State NVARCHAR(500), ZipCode NVARCHAR(50)
);

CREATE TABLE stg_Staff (
    StaffID NVARCHAR(50), FirstName NVARCHAR(500), LastName NVARCHAR(500), Email NVARCHAR(500),
    Phone NVARCHAR(50), Active NVARCHAR(50), StoreID NVARCHAR(50), ManagerID NVARCHAR(50)
);


CREATE TABLE stg_Orders (
    OrderID NVARCHAR(50), CustomerID NVARCHAR(50), OrderStatus NVARCHAR(50),
    OrderDate NVARCHAR(50), RequiredDate NVARCHAR(50), ShippedDate NVARCHAR(50),
    StoreID NVARCHAR(50), StaffID NVARCHAR(50)
);

CREATE TABLE stg_OrderItems (
    OrderID NVARCHAR(50), ItemNumber NVARCHAR(50), ProductID NVARCHAR(50),
    Quantity NVARCHAR(50), ListPrice NVARCHAR(50), Discount NVARCHAR(50)
);

CREATE TABLE stg_Stocks (StoreID NVARCHAR(50), ProductID NVARCHAR(50), Quantity NVARCHAR(50));
GO


-- Production: typed columns, primary and foreign keys
CREATE TABLE Brands (
    BrandID INT PRIMARY KEY,
    BrandName NVARCHAR(255) NOT NULL
);

CREATE TABLE Categories (
    CategoryID INT PRIMARY KEY,
    CategoryName NVARCHAR(255) NOT NULL
);

CREATE TABLE Products (
    ProductID INT PRIMARY KEY,
    ProductName NVARCHAR(255) NOT NULL,
    BrandID INT NOT NULL,
    CategoryID INT NOT NULL,
    ModelYear INT,
    ListPrice DECIMAL(10, 2),
    FOREIGN KEY (BrandID) REFERENCES Brands(BrandID),
    FOREIGN KEY (CategoryID) REFERENCES Categories(CategoryID)
);

CREATE TABLE Stores (
    StoreID INT PRIMARY KEY,
    StoreName NVARCHAR(255) NOT NULL,
    Phone NVARCHAR(20), Email NVARCHAR(255), Street NVARCHAR(255),
    City NVARCHAR(100), State NVARCHAR(50), ZipCode NVARCHAR(20)
);

CREATE TABLE Staff (
    StaffID INT PRIMARY KEY,
    FirstName NVARCHAR(100), LastName NVARCHAR(100), Email NVARCHAR(255), Phone NVARCHAR(20),
    Active BIT, StoreID INT NOT NULL, ManagerID INT,
    FOREIGN KEY (StoreID) REFERENCES Stores(StoreID),
    FOREIGN KEY (ManagerID) REFERENCES Staff(StaffID)
);

CREATE TABLE Customers (
    CustomerID INT PRIMARY KEY,
    FirstName NVARCHAR(100), LastName NVARCHAR(100), Phone NVARCHAR(20), Email NVARCHAR(255),
    Street NVARCHAR(255), City NVARCHAR(100), State NVARCHAR(50), ZipCode NVARCHAR(20)
);

CREATE TABLE Orders (
    OrderID INT PRIMARY KEY,
    CustomerID INT NOT NULL,
    OrderStatus TINYINT,
    OrderDate DATE NOT NULL,
    RequiredDate DATE,
    ShippedDate DATE,
    StoreID INT NOT NULL,
    StaffID INT NOT NULL,
    FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID),
    FOREIGN KEY (StoreID) REFERENCES Stores(StoreID),
    FOREIGN KEY (StaffID) REFERENCES Staff(StaffID)
);

CREATE TABLE OrderItems (
    OrderID INT NOT NULL, ItemNumber INT NOT NULL, ProductID INT NOT NULL,
    Quantity INT, ListPrice DECIMAL(10, 2), Discount DECIMAL(5, 2),
    PRIMARY KEY (OrderID, ItemNumber),
    FOREIGN KEY (OrderID) REFERENCES Orders(OrderID),
    FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);

CREATE TABLE Stocks (
    StoreID INT NOT NULL, ProductID INT NOT NULL, Quantity INT,
    PRIMARY KEY (StoreID, ProductID),
    FOREIGN KEY (StoreID) REFERENCES Stores(StoreID),
    FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);

CREATE TABLE DataLoadAudit (
    AuditID INT PRIMARY KEY IDENTITY(1,1), TableName NVARCHAR(100),
    LoadedRows INT, LoadDate DATETIME DEFAULT GETDATE(), Status NVARCHAR(50)
);

CREATE TABLE StagingLoadErrors (
    ErrorID INT PRIMARY KEY IDENTITY(1,1), TableName NVARCHAR(100),
    ErrorMessage NVARCHAR(1000), FailedData NVARCHAR(MAX), ErrorDate DATETIME DEFAULT GETDATE()
);
GO

CREATE NONCLUSTERED INDEX IX_Orders_CustomerID ON Orders(CustomerID);
CREATE NONCLUSTERED INDEX IX_Orders_StoreID ON Orders(StoreID);
CREATE NONCLUSTERED INDEX IX_Orders_OrderDate ON Orders(OrderDate);
CREATE NONCLUSTERED INDEX IX_OrderItems_ProductID ON OrderItems(ProductID);
CREATE NONCLUSTERED INDEX IX_Stocks_ProductID ON Stocks(ProductID);
CREATE NONCLUSTERED INDEX IX_Products_BrandID ON Products(BrandID);
CREATE NONCLUSTERED INDEX IX_Products_CategoryID ON Products(CategoryID);
CREATE NONCLUSTERED INDEX IX_Staff_StoreID ON Staff(StoreID);
GO
