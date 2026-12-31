-- SQL Server setup (instance configuration requires sysadmin):
-- SQL Server 2025: enable PolyBase once per instance (sysadmin; no restart).
EXEC sp_configure 'polybase enabled', 1;
RECONFIGURE;
GO

-- Public, anonymous storage: no credential and no master key needed.
CREATE EXTERNAL DATA SOURCE ProjectDataset
WITH (LOCATION = 'abs://datasets@projectdataset.blob.core.windows.net');
GO
-- Azure SQL Database setup (alternative to SQL Server setup):
-- Public, anonymous storage: no credential and no master key needed.
CREATE EXTERNAL DATA SOURCE ProjectDataset
WITH (LOCATION = 'abs://datasets@projectdataset.blob.core.windows.net');
GO
-- currencyexchange: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/currencyexchange/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- currencyexchange: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/currencyexchange/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- currencyexchange: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/currencyexchange/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [Date]         datetime2(7),
    [FromCurrency] varchar(8000),
    [ToCurrency]   varchar(8000),
    [Exchange]     numeric(20,5)
) AS r;
GO
-- currencyexchange: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/currencyexchange/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [Date]         datetime2(7) '$.Date',
    [FromCurrency] varchar(8000) '$.FromCurrency',
    [ToCurrency]   varchar(8000) '$.ToCurrency',
    [Exchange]     numeric(20,5) '$.Exchange'
) AS j;
GO
-- customer: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/customer/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- customer: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/customer/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- customer: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/customer/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CustomerKey]   int,
    [GeoAreaKey]    int,
    [StartDT]       datetime2(7),
    [EndDT]         datetime2(7),
    [Continent]     varchar(8000),
    [Gender]        varchar(8000),
    [Title]         varchar(8000),
    [GivenName]     varchar(8000),
    [MiddleInitial] varchar(8000),
    [Surname]       varchar(8000),
    [StreetAddress] varchar(8000),
    [City]          varchar(8000),
    [State]         varchar(8000),
    [StateFull]     varchar(8000),
    [ZipCode]       varchar(8000),
    [Country]       varchar(8000),
    [CountryFull]   varchar(8000),
    [Birthday]      datetime2(7),
    [Age]           int,
    [Occupation]    varchar(8000),
    [Company]       varchar(8000),
    [Vehicle]       varchar(8000),
    [Latitude]      numeric(20,5),
    [Longitude]     numeric(20,5)
) AS r;
GO
-- customer: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/customer/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CustomerKey]   int '$.CustomerKey',
    [GeoAreaKey]    int '$.GeoAreaKey',
    [StartDT]       datetime2(7) '$.StartDT',
    [EndDT]         datetime2(7) '$.EndDT',
    [Continent]     varchar(8000) '$.Continent',
    [Gender]        varchar(8000) '$.Gender',
    [Title]         varchar(8000) '$.Title',
    [GivenName]     varchar(8000) '$.GivenName',
    [MiddleInitial] varchar(8000) '$.MiddleInitial',
    [Surname]       varchar(8000) '$.Surname',
    [StreetAddress] varchar(8000) '$.StreetAddress',
    [City]          varchar(8000) '$.City',
    [State]         varchar(8000) '$.State',
    [StateFull]     varchar(8000) '$.StateFull',
    [ZipCode]       varchar(8000) '$.ZipCode',
    [Country]       varchar(8000) '$.Country',
    [CountryFull]   varchar(8000) '$.CountryFull',
    [Birthday]      datetime2(7) '$.Birthday',
    [Age]           int '$.Age',
    [Occupation]    varchar(8000) '$.Occupation',
    [Company]       varchar(8000) '$.Company',
    [Vehicle]       varchar(8000) '$.Vehicle',
    [Latitude]      numeric(20,5) '$.Latitude',
    [Longitude]     numeric(20,5) '$.Longitude'
) AS j;
GO
-- date: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/date/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- date: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/date/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- date: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/date/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [Date]              datetime2(7),
    [DateKey]           varchar(8000),
    [Year]              int,
    [YearQuarter]       varchar(8000),
    [YearQuarterNumber] int,
    [Quarter]           varchar(8000),
    [YearMonth]         varchar(8000),
    [YearMonthShort]    varchar(8000),
    [YearMonthNumber]   int,
    [Month]             varchar(8000),
    [MonthShort]        varchar(8000),
    [MonthNumber]       int,
    [DayofWeek]         varchar(8000),
    [DayofWeekShort]    varchar(8000),
    [DayofWeekNumber]   int,
    [WorkingDay]        int,
    [WorkingDayNumber]  int
) AS r;
GO
-- date: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/date/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [Date]              datetime2(7) '$.Date',
    [DateKey]           varchar(8000) '$.DateKey',
    [Year]              int '$.Year',
    [YearQuarter]       varchar(8000) '$.YearQuarter',
    [YearQuarterNumber] int '$.YearQuarterNumber',
    [Quarter]           varchar(8000) '$.Quarter',
    [YearMonth]         varchar(8000) '$.YearMonth',
    [YearMonthShort]    varchar(8000) '$.YearMonthShort',
    [YearMonthNumber]   int '$.YearMonthNumber',
    [Month]             varchar(8000) '$.Month',
    [MonthShort]        varchar(8000) '$.MonthShort',
    [MonthNumber]       int '$.MonthNumber',
    [DayofWeek]         varchar(8000) '$.DayofWeek',
    [DayofWeekShort]    varchar(8000) '$.DayofWeekShort',
    [DayofWeekNumber]   int '$.DayofWeekNumber',
    [WorkingDay]        int '$.WorkingDay',
    [WorkingDayNumber]  int '$.WorkingDayNumber'
) AS j;
GO
-- orderrows: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/orderrows/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- orderrows: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/orderrows/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- orderrows: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/orderrows/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [OrderKey]   bigint,
    [RowNumber]  int,
    [ProductKey] int,
    [Quantity]   int,
    [UnitPrice]  numeric(20,5),
    [NetPrice]   numeric(20,5),
    [UnitCost]   numeric(20,5)
) AS r;
GO
-- orderrows: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/orderrows/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [OrderKey]   bigint '$.OrderKey',
    [RowNumber]  int '$.RowNumber',
    [ProductKey] int '$.ProductKey',
    [Quantity]   int '$.Quantity',
    [UnitPrice]  numeric(20,5) '$.UnitPrice',
    [NetPrice]   numeric(20,5) '$.NetPrice',
    [UnitCost]   numeric(20,5) '$.UnitCost'
) AS j;
GO
-- orders: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- orders: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/orders/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- orders: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/orders/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [OrderKey]     bigint,
    [CustomerKey]  int,
    [StoreKey]     int,
    [DT]           datetime2(7),
    [DeliveryDate] datetime2(7),
    [CurrencyCode] varchar(8000)
) AS r;
GO
-- orders: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/orders/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [OrderKey]     bigint '$.OrderKey',
    [CustomerKey]  int '$.CustomerKey',
    [StoreKey]     int '$.StoreKey',
    [DT]           datetime2(7) '$.DT',
    [DeliveryDate] datetime2(7) '$.DeliveryDate',
    [CurrencyCode] varchar(8000) '$.CurrencyCode'
) AS j;
GO
-- product: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/product/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- product: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/product/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- product: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/product/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [ProductKey]      int,
    [ProductCode]     varchar(8000),
    [ProductName]     varchar(8000),
    [Manufacturer]    varchar(8000),
    [Brand]           varchar(8000),
    [Color]           varchar(8000),
    [WeightUnit]      varchar(8000),
    [Weight]          numeric(20,5),
    [Cost]            numeric(20,5),
    [Price]           numeric(20,5),
    [CategoryKey]     int,
    [CategoryName]    varchar(8000),
    [SubCategoryKey]  int,
    [SubCategoryName] varchar(8000)
) AS r;
GO
-- product: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/product/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [ProductKey]      int '$.ProductKey',
    [ProductCode]     varchar(8000) '$.ProductCode',
    [ProductName]     varchar(8000) '$.ProductName',
    [Manufacturer]    varchar(8000) '$.Manufacturer',
    [Brand]           varchar(8000) '$.Brand',
    [Color]           varchar(8000) '$.Color',
    [WeightUnit]      varchar(8000) '$.WeightUnit',
    [Weight]          numeric(20,5) '$.Weight',
    [Cost]            numeric(20,5) '$.Cost',
    [Price]           numeric(20,5) '$.Price',
    [CategoryKey]     int '$.CategoryKey',
    [CategoryName]    varchar(8000) '$.CategoryName',
    [SubCategoryKey]  int '$.SubCategoryKey',
    [SubCategoryName] varchar(8000) '$.SubCategoryName'
) AS j;
GO
-- sales: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/sales/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/sales/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/sales/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [OrderKey]     bigint,
    [LineNumber]   int,
    [OrderDate]    datetime2(7),
    [DeliveryDate] datetime2(7),
    [CustomerKey]  int,
    [StoreKey]     int,
    [ProductKey]   int,
    [Quantity]     int,
    [UnitPrice]    numeric(20,5),
    [NetPrice]     numeric(20,5),
    [UnitCost]     numeric(20,5),
    [CurrencyCode] varchar(8000),
    [ExchangeRate] numeric(20,5)
) AS r;
GO
-- sales: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/sales/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [OrderKey]     bigint '$.OrderKey',
    [LineNumber]   int '$.LineNumber',
    [OrderDate]    datetime2(7) '$.OrderDate',
    [DeliveryDate] datetime2(7) '$.DeliveryDate',
    [CustomerKey]  int '$.CustomerKey',
    [StoreKey]     int '$.StoreKey',
    [ProductKey]   int '$.ProductKey',
    [Quantity]     int '$.Quantity',
    [UnitPrice]    numeric(20,5) '$.UnitPrice',
    [NetPrice]     numeric(20,5) '$.NetPrice',
    [UnitCost]     numeric(20,5) '$.UnitCost',
    [CurrencyCode] varchar(8000) '$.CurrencyCode',
    [ExchangeRate] numeric(20,5) '$.ExchangeRate'
) AS j;
GO
-- store: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/parquet/store/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- store: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/delta/store/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- store: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'contoso/1m/csv/store/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StoreKey]     int,
    [StoreCode]    int,
    [GeoAreaKey]   int,
    [CountryCode]  varchar(8000),
    [CountryName]  varchar(8000),
    [State]        varchar(8000),
    [OpenDate]     datetime2(7),
    [CloseDate]    datetime2(7),
    [Description]  varchar(8000),
    [SquareMeters] int,
    [Status]       varchar(8000)
) AS r;
GO
-- store: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'contoso/1m/json/store/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StoreKey]     int '$.StoreKey',
    [StoreCode]    int '$.StoreCode',
    [GeoAreaKey]   int '$.GeoAreaKey',
    [CountryCode]  varchar(8000) '$.CountryCode',
    [CountryName]  varchar(8000) '$.CountryName',
    [State]        varchar(8000) '$.State',
    [OpenDate]     datetime2(7) '$.OpenDate',
    [CloseDate]    datetime2(7) '$.CloseDate',
    [Description]  varchar(8000) '$.Description',
    [SquareMeters] int '$.SquareMeters',
    [Status]       varchar(8000) '$.Status'
) AS j;
GO
-- Database views:
CREATE SCHEMA [contoso];
GO

CREATE OR ALTER VIEW [contoso].[currencyexchange] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/currencyexchange/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[customer] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/customer/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[date] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/date/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[orderrows] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/orderrows/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[orders] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[product] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/product/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[sales] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/sales/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [contoso].[store] AS
SELECT * FROM OPENROWSET(
    BULK 'contoso/1m/parquet/store/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- Joins (same session as database views):
-- Stage the needed columns once, then join. Joining many PolyBase views directly
-- was very slow on SQL Server 2025 Express in our tests; staging took seconds.
SELECT OrderKey, LineNumber, OrderDate, CustomerKey, StoreKey, ProductKey,
       CurrencyCode, ExchangeRate, Quantity, NetPrice INTO #sales FROM contoso.sales;
SELECT OrderKey, CustomerKey, StoreKey INTO #orders FROM contoso.orders;
SELECT OrderKey, RowNumber, ProductKey INTO #orderrows FROM contoso.orderrows;
SELECT CustomerKey INTO #customer FROM contoso.customer;
SELECT ProductKey INTO #product FROM contoso.product;
SELECT StoreKey, CountryName INTO #store FROM contoso.store;
SELECT [Date], [Year] INTO #date FROM contoso.[date];
SELECT [Date], FromCurrency, ToCurrency, Exchange INTO #currencyexchange FROM contoso.currencyexchange;

-- All 8 tables: expect 2,349,091 sales lines.
SELECT COUNT_BIG(*) AS matched_sales_lines
FROM #sales            AS s
JOIN #orders           AS o  ON o.OrderKey = s.OrderKey AND o.CustomerKey = s.CustomerKey AND o.StoreKey = s.StoreKey
JOIN #orderrows        AS r  ON r.OrderKey = o.OrderKey AND r.RowNumber = s.LineNumber AND r.ProductKey = s.ProductKey
JOIN #customer         AS c  ON c.CustomerKey = o.CustomerKey
JOIN #product          AS p  ON p.ProductKey = r.ProductKey
JOIN #store            AS st ON st.StoreKey = o.StoreKey
JOIN #date             AS d  ON d.[Date] = s.OrderDate
JOIN #currencyexchange AS x  ON x.[Date] = d.[Date] AND x.FromCurrency = s.CurrencyCode AND x.ToCurrency = 'USD';

-- Net sales in USD by store country and year
SELECT st.CountryName AS store_country, d.[Year] AS order_year,
       SUM(s.Quantity * s.NetPrice * s.ExchangeRate) AS net_sales_usd
FROM #sales AS s
JOIN #store AS st ON st.StoreKey = s.StoreKey
JOIN #date  AS d  ON d.[Date] = s.OrderDate
GROUP BY st.CountryName, d.[Year]
ORDER BY store_country, order_year;
GO
