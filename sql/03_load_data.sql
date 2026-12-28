-- 3/3. Loads nine CSV files into staging and moves clean rows to production.
-- The path is read by the SQL Server service, not by your client:
-- replace D:\BikeStoreData\ if your files are in another folder.

USE BikeStore;
GO

TRUNCATE TABLE stg_Brands;
BULK INSERT stg_Brands FROM 'D:\BikeStoreData\brands.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Categories;
BULK INSERT stg_Categories FROM 'D:\BikeStoreData\categories.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Products;
BULK INSERT stg_Products FROM 'D:\BikeStoreData\products.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Stores;
BULK INSERT stg_Stores FROM 'D:\BikeStoreData\stores.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Customers;
BULK INSERT stg_Customers FROM 'D:\BikeStoreData\customers.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Staff;
BULK INSERT stg_Staff FROM 'D:\BikeStoreData\staffs.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Orders;
BULK INSERT stg_Orders FROM 'D:\BikeStoreData\orders.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_OrderItems;
BULK INSERT stg_OrderItems FROM 'D:\BikeStoreData\order_items.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');

TRUNCATE TABLE stg_Stocks;
BULK INSERT stg_Stocks FROM 'D:\BikeStoreData\stocks.csv'
WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '\n', TABLOCK, CODEPAGE = '65001');
GO

EXEC sp_TransferStagingToProduction;
GO

SELECT 'Brands' AS TableName, COUNT(*) AS Cnt FROM Brands
UNION ALL SELECT 'Categories', COUNT(*) FROM Categories
UNION ALL SELECT 'Products', COUNT(*) FROM Products
UNION ALL SELECT 'Stores', COUNT(*) FROM Stores
UNION ALL SELECT 'Customers', COUNT(*) FROM Customers
UNION ALL SELECT 'Staff', COUNT(*) FROM Staff
UNION ALL SELECT 'Orders', COUNT(*) FROM Orders
UNION ALL SELECT 'OrderItems', COUNT(*) FROM OrderItems
UNION ALL SELECT 'Stocks', COUNT(*) FROM Stocks
ORDER BY TableName;
