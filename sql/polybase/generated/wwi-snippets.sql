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
-- application_cities: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_cities/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_cities: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_cities/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_cities: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_cities/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CityID]                   int,
    [CityName]                 varchar(8000),
    [StateProvinceID]          int,
    [Location]                 varchar(8000),
    [LatestRecordedPopulation] bigint,
    [LastEditedBy]             int,
    [ValidFrom]                datetime2(7),
    [ValidTo]                  datetime2(7)
) AS r;
GO
-- application_cities: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_cities/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CityID]                   int '$.CityID',
    [CityName]                 varchar(8000) '$.CityName',
    [StateProvinceID]          int '$.StateProvinceID',
    [Location]                 varchar(8000) '$.Location',
    [LatestRecordedPopulation] bigint '$.LatestRecordedPopulation',
    [LastEditedBy]             int '$.LastEditedBy',
    [ValidFrom]                datetime2(7) '$.ValidFrom',
    [ValidTo]                  datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_countries: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_countries/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_countries: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_countries/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_countries: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_countries/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CountryID]                int,
    [CountryName]              varchar(8000),
    [FormalName]               varchar(8000),
    [IsoAlpha3Code]            varchar(8000),
    [IsoNumericCode]           int,
    [CountryType]              varchar(8000),
    [LatestRecordedPopulation] bigint,
    [Continent]                varchar(8000),
    [Region]                   varchar(8000),
    [Subregion]                varchar(8000),
    [Border]                   varchar(8000),
    [LastEditedBy]             int,
    [ValidFrom]                datetime2(7),
    [ValidTo]                  datetime2(7)
) AS r;
GO
-- application_countries: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_countries/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CountryID]                int '$.CountryID',
    [CountryName]              varchar(8000) '$.CountryName',
    [FormalName]               varchar(8000) '$.FormalName',
    [IsoAlpha3Code]            varchar(8000) '$.IsoAlpha3Code',
    [IsoNumericCode]           int '$.IsoNumericCode',
    [CountryType]              varchar(8000) '$.CountryType',
    [LatestRecordedPopulation] bigint '$.LatestRecordedPopulation',
    [Continent]                varchar(8000) '$.Continent',
    [Region]                   varchar(8000) '$.Region',
    [Subregion]                varchar(8000) '$.Subregion',
    [Border]                   varchar(8000) '$.Border',
    [LastEditedBy]             int '$.LastEditedBy',
    [ValidFrom]                datetime2(7) '$.ValidFrom',
    [ValidTo]                  datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_deliverymethods: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_deliverymethods/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_deliverymethods: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_deliverymethods/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_deliverymethods: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_deliverymethods/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [DeliveryMethodID]   int,
    [DeliveryMethodName] varchar(8000),
    [LastEditedBy]       int,
    [ValidFrom]          datetime2(7),
    [ValidTo]            datetime2(7)
) AS r;
GO
-- application_deliverymethods: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_deliverymethods/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [DeliveryMethodID]   int '$.DeliveryMethodID',
    [DeliveryMethodName] varchar(8000) '$.DeliveryMethodName',
    [LastEditedBy]       int '$.LastEditedBy',
    [ValidFrom]          datetime2(7) '$.ValidFrom',
    [ValidTo]            datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_paymentmethods: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_paymentmethods/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_paymentmethods: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_paymentmethods/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_paymentmethods: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_paymentmethods/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [PaymentMethodID]   int,
    [PaymentMethodName] varchar(8000),
    [LastEditedBy]      int,
    [ValidFrom]         datetime2(7),
    [ValidTo]           datetime2(7)
) AS r;
GO
-- application_paymentmethods: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_paymentmethods/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [PaymentMethodID]   int '$.PaymentMethodID',
    [PaymentMethodName] varchar(8000) '$.PaymentMethodName',
    [LastEditedBy]      int '$.LastEditedBy',
    [ValidFrom]         datetime2(7) '$.ValidFrom',
    [ValidTo]           datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_people: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_people/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_people: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_people/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_people: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_people/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [PersonID]                int,
    [FullName]                varchar(8000),
    [PreferredName]           varchar(8000),
    [SearchName]              varchar(8000),
    [IsPermittedToLogon]      bit,
    [LogonName]               varchar(8000),
    [IsExternalLogonProvider] bit,
    [HashedPassword]          varbinary(8000),
    [IsSystemUser]            bit,
    [IsEmployee]              bit,
    [IsSalesperson]           bit,
    [UserPreferences]         varchar(8000),
    [PhoneNumber]             varchar(8000),
    [FaxNumber]               varchar(8000),
    [EmailAddress]            varchar(8000),
    [Photo]                   varbinary(8000),
    [CustomFields]            varchar(8000),
    [OtherLanguages]          varchar(8000),
    [LastEditedBy]            int,
    [ValidFrom]               datetime2(7),
    [ValidTo]                 datetime2(7)
) AS r;
GO
-- application_people: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_people/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [PersonID]                int '$.PersonID',
    [FullName]                varchar(8000) '$.FullName',
    [PreferredName]           varchar(8000) '$.PreferredName',
    [SearchName]              varchar(8000) '$.SearchName',
    [IsPermittedToLogon]      bit '$.IsPermittedToLogon',
    [LogonName]               varchar(8000) '$.LogonName',
    [IsExternalLogonProvider] bit '$.IsExternalLogonProvider',
    [HashedPassword]          varbinary(8000) '$.HashedPassword',
    [IsSystemUser]            bit '$.IsSystemUser',
    [IsEmployee]              bit '$.IsEmployee',
    [IsSalesperson]           bit '$.IsSalesperson',
    [UserPreferences]         varchar(8000) '$.UserPreferences',
    [PhoneNumber]             varchar(8000) '$.PhoneNumber',
    [FaxNumber]               varchar(8000) '$.FaxNumber',
    [EmailAddress]            varchar(8000) '$.EmailAddress',
    [Photo]                   varbinary(8000) '$.Photo',
    [CustomFields]            varchar(8000) '$.CustomFields',
    [OtherLanguages]          varchar(8000) '$.OtherLanguages',
    [LastEditedBy]            int '$.LastEditedBy',
    [ValidFrom]               datetime2(7) '$.ValidFrom',
    [ValidTo]                 datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_stateprovinces: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_stateprovinces/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_stateprovinces: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_stateprovinces/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_stateprovinces: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_stateprovinces/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StateProvinceID]          int,
    [StateProvinceCode]        varchar(8000),
    [StateProvinceName]        varchar(8000),
    [CountryID]                int,
    [SalesTerritory]           varchar(8000),
    [Border]                   varchar(8000),
    [LatestRecordedPopulation] bigint,
    [LastEditedBy]             int,
    [ValidFrom]                datetime2(7),
    [ValidTo]                  datetime2(7)
) AS r;
GO
-- application_stateprovinces: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_stateprovinces/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StateProvinceID]          int '$.StateProvinceID',
    [StateProvinceCode]        varchar(8000) '$.StateProvinceCode',
    [StateProvinceName]        varchar(8000) '$.StateProvinceName',
    [CountryID]                int '$.CountryID',
    [SalesTerritory]           varchar(8000) '$.SalesTerritory',
    [Border]                   varchar(8000) '$.Border',
    [LatestRecordedPopulation] bigint '$.LatestRecordedPopulation',
    [LastEditedBy]             int '$.LastEditedBy',
    [ValidFrom]                datetime2(7) '$.ValidFrom',
    [ValidTo]                  datetime2(7) '$.ValidTo'
) AS j;
GO
-- application_systemparameters: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_systemparameters/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_systemparameters: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_systemparameters/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_systemparameters: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_systemparameters/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [SystemParameterID]    int,
    [DeliveryAddressLine1] varchar(8000),
    [DeliveryAddressLine2] varchar(8000),
    [DeliveryCityID]       int,
    [DeliveryPostalCode]   varchar(8000),
    [DeliveryLocation]     varchar(8000),
    [PostalAddressLine1]   varchar(8000),
    [PostalAddressLine2]   varchar(8000),
    [PostalCityID]         int,
    [PostalPostalCode]     varchar(8000),
    [ApplicationSettings]  varchar(8000),
    [LastEditedBy]         int,
    [LastEditedWhen]       datetime2(7)
) AS r;
GO
-- application_systemparameters: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_systemparameters/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [SystemParameterID]    int '$.SystemParameterID',
    [DeliveryAddressLine1] varchar(8000) '$.DeliveryAddressLine1',
    [DeliveryAddressLine2] varchar(8000) '$.DeliveryAddressLine2',
    [DeliveryCityID]       int '$.DeliveryCityID',
    [DeliveryPostalCode]   varchar(8000) '$.DeliveryPostalCode',
    [DeliveryLocation]     varchar(8000) '$.DeliveryLocation',
    [PostalAddressLine1]   varchar(8000) '$.PostalAddressLine1',
    [PostalAddressLine2]   varchar(8000) '$.PostalAddressLine2',
    [PostalCityID]         int '$.PostalCityID',
    [PostalPostalCode]     varchar(8000) '$.PostalPostalCode',
    [ApplicationSettings]  varchar(8000) '$.ApplicationSettings',
    [LastEditedBy]         int '$.LastEditedBy',
    [LastEditedWhen]       datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- application_transactiontypes: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_transactiontypes/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- application_transactiontypes: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/application_transactiontypes/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- application_transactiontypes: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/application_transactiontypes/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [TransactionTypeID]   int,
    [TransactionTypeName] varchar(8000),
    [LastEditedBy]        int,
    [ValidFrom]           datetime2(7),
    [ValidTo]             datetime2(7)
) AS r;
GO
-- application_transactiontypes: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/application_transactiontypes/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [TransactionTypeID]   int '$.TransactionTypeID',
    [TransactionTypeName] varchar(8000) '$.TransactionTypeName',
    [LastEditedBy]        int '$.LastEditedBy',
    [ValidFrom]           datetime2(7) '$.ValidFrom',
    [ValidTo]             datetime2(7) '$.ValidTo'
) AS j;
GO
-- purchasing_purchaseorderlines: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_purchaseorderlines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- purchasing_purchaseorderlines: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/purchasing_purchaseorderlines/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- purchasing_purchaseorderlines: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/purchasing_purchaseorderlines/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [PurchaseOrderLineID]       int,
    [PurchaseOrderID]           int,
    [StockItemID]               int,
    [OrderedOuters]             int,
    [Description]               varchar(8000),
    [ReceivedOuters]            int,
    [PackageTypeID]             int,
    [ExpectedUnitPricePerOuter] decimal(18,2),
    [LastReceiptDate]           date,
    [IsOrderLineFinalized]      bit,
    [LastEditedBy]              int,
    [LastEditedWhen]            datetime2(7)
) AS r;
GO
-- purchasing_purchaseorderlines: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/purchasing_purchaseorderlines/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [PurchaseOrderLineID]       int '$.PurchaseOrderLineID',
    [PurchaseOrderID]           int '$.PurchaseOrderID',
    [StockItemID]               int '$.StockItemID',
    [OrderedOuters]             int '$.OrderedOuters',
    [Description]               varchar(8000) '$.Description',
    [ReceivedOuters]            int '$.ReceivedOuters',
    [PackageTypeID]             int '$.PackageTypeID',
    [ExpectedUnitPricePerOuter] decimal(18,2) '$.ExpectedUnitPricePerOuter',
    [LastReceiptDate]           date '$.LastReceiptDate',
    [IsOrderLineFinalized]      bit '$.IsOrderLineFinalized',
    [LastEditedBy]              int '$.LastEditedBy',
    [LastEditedWhen]            datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- purchasing_purchaseorders: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_purchaseorders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- purchasing_purchaseorders: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/purchasing_purchaseorders/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- purchasing_purchaseorders: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/purchasing_purchaseorders/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [PurchaseOrderID]      int,
    [SupplierID]           int,
    [OrderDate]            date,
    [DeliveryMethodID]     int,
    [ContactPersonID]      int,
    [ExpectedDeliveryDate] date,
    [SupplierReference]    varchar(8000),
    [IsOrderFinalized]     bit,
    [Comments]             varchar(8000),
    [InternalComments]     varchar(8000),
    [LastEditedBy]         int,
    [LastEditedWhen]       datetime2(7)
) AS r;
GO
-- purchasing_purchaseorders: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/purchasing_purchaseorders/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [PurchaseOrderID]      int '$.PurchaseOrderID',
    [SupplierID]           int '$.SupplierID',
    [OrderDate]            date '$.OrderDate',
    [DeliveryMethodID]     int '$.DeliveryMethodID',
    [ContactPersonID]      int '$.ContactPersonID',
    [ExpectedDeliveryDate] date '$.ExpectedDeliveryDate',
    [SupplierReference]    varchar(8000) '$.SupplierReference',
    [IsOrderFinalized]     bit '$.IsOrderFinalized',
    [Comments]             varchar(8000) '$.Comments',
    [InternalComments]     varchar(8000) '$.InternalComments',
    [LastEditedBy]         int '$.LastEditedBy',
    [LastEditedWhen]       datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- purchasing_suppliercategories: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliercategories/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- purchasing_suppliercategories: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/purchasing_suppliercategories/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- purchasing_suppliercategories: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/purchasing_suppliercategories/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [SupplierCategoryID]   int,
    [SupplierCategoryName] varchar(8000),
    [LastEditedBy]         int,
    [ValidFrom]            datetime2(7),
    [ValidTo]              datetime2(7)
) AS r;
GO
-- purchasing_suppliercategories: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/purchasing_suppliercategories/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [SupplierCategoryID]   int '$.SupplierCategoryID',
    [SupplierCategoryName] varchar(8000) '$.SupplierCategoryName',
    [LastEditedBy]         int '$.LastEditedBy',
    [ValidFrom]            datetime2(7) '$.ValidFrom',
    [ValidTo]              datetime2(7) '$.ValidTo'
) AS j;
GO
-- purchasing_suppliers: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliers/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- purchasing_suppliers: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/purchasing_suppliers/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- purchasing_suppliers: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/purchasing_suppliers/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [SupplierID]               int,
    [SupplierName]             varchar(8000),
    [SupplierCategoryID]       int,
    [PrimaryContactPersonID]   int,
    [AlternateContactPersonID] int,
    [DeliveryMethodID]         int,
    [DeliveryCityID]           int,
    [PostalCityID]             int,
    [SupplierReference]        varchar(8000),
    [BankAccountName]          varchar(8000),
    [BankAccountBranch]        varchar(8000),
    [BankAccountCode]          varchar(8000),
    [BankAccountNumber]        varchar(8000),
    [BankInternationalCode]    varchar(8000),
    [PaymentDays]              int,
    [InternalComments]         varchar(8000),
    [PhoneNumber]              varchar(8000),
    [FaxNumber]                varchar(8000),
    [WebsiteURL]               varchar(8000),
    [DeliveryAddressLine1]     varchar(8000),
    [DeliveryAddressLine2]     varchar(8000),
    [DeliveryPostalCode]       varchar(8000),
    [DeliveryLocation]         varchar(8000),
    [PostalAddressLine1]       varchar(8000),
    [PostalAddressLine2]       varchar(8000),
    [PostalPostalCode]         varchar(8000),
    [LastEditedBy]             int,
    [ValidFrom]                datetime2(7),
    [ValidTo]                  datetime2(7)
) AS r;
GO
-- purchasing_suppliers: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/purchasing_suppliers/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [SupplierID]               int '$.SupplierID',
    [SupplierName]             varchar(8000) '$.SupplierName',
    [SupplierCategoryID]       int '$.SupplierCategoryID',
    [PrimaryContactPersonID]   int '$.PrimaryContactPersonID',
    [AlternateContactPersonID] int '$.AlternateContactPersonID',
    [DeliveryMethodID]         int '$.DeliveryMethodID',
    [DeliveryCityID]           int '$.DeliveryCityID',
    [PostalCityID]             int '$.PostalCityID',
    [SupplierReference]        varchar(8000) '$.SupplierReference',
    [BankAccountName]          varchar(8000) '$.BankAccountName',
    [BankAccountBranch]        varchar(8000) '$.BankAccountBranch',
    [BankAccountCode]          varchar(8000) '$.BankAccountCode',
    [BankAccountNumber]        varchar(8000) '$.BankAccountNumber',
    [BankInternationalCode]    varchar(8000) '$.BankInternationalCode',
    [PaymentDays]              int '$.PaymentDays',
    [InternalComments]         varchar(8000) '$.InternalComments',
    [PhoneNumber]              varchar(8000) '$.PhoneNumber',
    [FaxNumber]                varchar(8000) '$.FaxNumber',
    [WebsiteURL]               varchar(8000) '$.WebsiteURL',
    [DeliveryAddressLine1]     varchar(8000) '$.DeliveryAddressLine1',
    [DeliveryAddressLine2]     varchar(8000) '$.DeliveryAddressLine2',
    [DeliveryPostalCode]       varchar(8000) '$.DeliveryPostalCode',
    [DeliveryLocation]         varchar(8000) '$.DeliveryLocation',
    [PostalAddressLine1]       varchar(8000) '$.PostalAddressLine1',
    [PostalAddressLine2]       varchar(8000) '$.PostalAddressLine2',
    [PostalPostalCode]         varchar(8000) '$.PostalPostalCode',
    [LastEditedBy]             int '$.LastEditedBy',
    [ValidFrom]                datetime2(7) '$.ValidFrom',
    [ValidTo]                  datetime2(7) '$.ValidTo'
) AS j;
GO
-- purchasing_suppliertransactions: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliertransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- purchasing_suppliertransactions: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/purchasing_suppliertransactions/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- purchasing_suppliertransactions: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/purchasing_suppliertransactions/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [SupplierTransactionID] int,
    [SupplierID]            int,
    [TransactionTypeID]     int,
    [PurchaseOrderID]       int,
    [PaymentMethodID]       int,
    [SupplierInvoiceNumber] varchar(8000),
    [TransactionDate]       date,
    [AmountExcludingTax]    decimal(18,2),
    [TaxAmount]             decimal(18,2),
    [TransactionAmount]     decimal(18,2),
    [OutstandingBalance]    decimal(18,2),
    [FinalizationDate]      date,
    [IsFinalized]           bit,
    [LastEditedBy]          int,
    [LastEditedWhen]        datetime2(7)
) AS r;
GO
-- purchasing_suppliertransactions: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/purchasing_suppliertransactions/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [SupplierTransactionID] int '$.SupplierTransactionID',
    [SupplierID]            int '$.SupplierID',
    [TransactionTypeID]     int '$.TransactionTypeID',
    [PurchaseOrderID]       int '$.PurchaseOrderID',
    [PaymentMethodID]       int '$.PaymentMethodID',
    [SupplierInvoiceNumber] varchar(8000) '$.SupplierInvoiceNumber',
    [TransactionDate]       date '$.TransactionDate',
    [AmountExcludingTax]    decimal(18,2) '$.AmountExcludingTax',
    [TaxAmount]             decimal(18,2) '$.TaxAmount',
    [TransactionAmount]     decimal(18,2) '$.TransactionAmount',
    [OutstandingBalance]    decimal(18,2) '$.OutstandingBalance',
    [FinalizationDate]      date '$.FinalizationDate',
    [IsFinalized]           bit '$.IsFinalized',
    [LastEditedBy]          int '$.LastEditedBy',
    [LastEditedWhen]        datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_buyinggroups: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_buyinggroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_buyinggroups: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_buyinggroups/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_buyinggroups: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_buyinggroups/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [BuyingGroupID]   int,
    [BuyingGroupName] varchar(8000),
    [LastEditedBy]    int,
    [ValidFrom]       datetime2(7),
    [ValidTo]         datetime2(7)
) AS r;
GO
-- sales_buyinggroups: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_buyinggroups/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [BuyingGroupID]   int '$.BuyingGroupID',
    [BuyingGroupName] varchar(8000) '$.BuyingGroupName',
    [LastEditedBy]    int '$.LastEditedBy',
    [ValidFrom]       datetime2(7) '$.ValidFrom',
    [ValidTo]         datetime2(7) '$.ValidTo'
) AS j;
GO
-- sales_customercategories: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customercategories/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_customercategories: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_customercategories/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_customercategories: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_customercategories/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CustomerCategoryID]   int,
    [CustomerCategoryName] varchar(8000),
    [LastEditedBy]         int,
    [ValidFrom]            datetime2(7),
    [ValidTo]              datetime2(7)
) AS r;
GO
-- sales_customercategories: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_customercategories/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CustomerCategoryID]   int '$.CustomerCategoryID',
    [CustomerCategoryName] varchar(8000) '$.CustomerCategoryName',
    [LastEditedBy]         int '$.LastEditedBy',
    [ValidFrom]            datetime2(7) '$.ValidFrom',
    [ValidTo]              datetime2(7) '$.ValidTo'
) AS j;
GO
-- sales_customers: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customers/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_customers: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_customers/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_customers: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_customers/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CustomerID]                 int,
    [CustomerName]               varchar(8000),
    [BillToCustomerID]           int,
    [CustomerCategoryID]         int,
    [BuyingGroupID]              int,
    [PrimaryContactPersonID]     int,
    [AlternateContactPersonID]   int,
    [DeliveryMethodID]           int,
    [DeliveryCityID]             int,
    [PostalCityID]               int,
    [CreditLimit]                decimal(18,2),
    [AccountOpenedDate]          date,
    [StandardDiscountPercentage] decimal(18,3),
    [IsStatementSent]            bit,
    [IsOnCreditHold]             bit,
    [PaymentDays]                int,
    [PhoneNumber]                varchar(8000),
    [FaxNumber]                  varchar(8000),
    [DeliveryRun]                varchar(8000),
    [RunPosition]                varchar(8000),
    [WebsiteURL]                 varchar(8000),
    [DeliveryAddressLine1]       varchar(8000),
    [DeliveryAddressLine2]       varchar(8000),
    [DeliveryPostalCode]         varchar(8000),
    [DeliveryLocation]           varchar(8000),
    [PostalAddressLine1]         varchar(8000),
    [PostalAddressLine2]         varchar(8000),
    [PostalPostalCode]           varchar(8000),
    [LastEditedBy]               int,
    [ValidFrom]                  datetime2(7),
    [ValidTo]                    datetime2(7)
) AS r;
GO
-- sales_customers: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_customers/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CustomerID]                 int '$.CustomerID',
    [CustomerName]               varchar(8000) '$.CustomerName',
    [BillToCustomerID]           int '$.BillToCustomerID',
    [CustomerCategoryID]         int '$.CustomerCategoryID',
    [BuyingGroupID]              int '$.BuyingGroupID',
    [PrimaryContactPersonID]     int '$.PrimaryContactPersonID',
    [AlternateContactPersonID]   int '$.AlternateContactPersonID',
    [DeliveryMethodID]           int '$.DeliveryMethodID',
    [DeliveryCityID]             int '$.DeliveryCityID',
    [PostalCityID]               int '$.PostalCityID',
    [CreditLimit]                decimal(18,2) '$.CreditLimit',
    [AccountOpenedDate]          date '$.AccountOpenedDate',
    [StandardDiscountPercentage] decimal(18,3) '$.StandardDiscountPercentage',
    [IsStatementSent]            bit '$.IsStatementSent',
    [IsOnCreditHold]             bit '$.IsOnCreditHold',
    [PaymentDays]                int '$.PaymentDays',
    [PhoneNumber]                varchar(8000) '$.PhoneNumber',
    [FaxNumber]                  varchar(8000) '$.FaxNumber',
    [DeliveryRun]                varchar(8000) '$.DeliveryRun',
    [RunPosition]                varchar(8000) '$.RunPosition',
    [WebsiteURL]                 varchar(8000) '$.WebsiteURL',
    [DeliveryAddressLine1]       varchar(8000) '$.DeliveryAddressLine1',
    [DeliveryAddressLine2]       varchar(8000) '$.DeliveryAddressLine2',
    [DeliveryPostalCode]         varchar(8000) '$.DeliveryPostalCode',
    [DeliveryLocation]           varchar(8000) '$.DeliveryLocation',
    [PostalAddressLine1]         varchar(8000) '$.PostalAddressLine1',
    [PostalAddressLine2]         varchar(8000) '$.PostalAddressLine2',
    [PostalPostalCode]           varchar(8000) '$.PostalPostalCode',
    [LastEditedBy]               int '$.LastEditedBy',
    [ValidFrom]                  datetime2(7) '$.ValidFrom',
    [ValidTo]                    datetime2(7) '$.ValidTo'
) AS j;
GO
-- sales_customertransactions: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customertransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_customertransactions: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_customertransactions/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_customertransactions: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_customertransactions/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [CustomerTransactionID] int,
    [CustomerID]            int,
    [TransactionTypeID]     int,
    [InvoiceID]             int,
    [PaymentMethodID]       int,
    [TransactionDate]       date,
    [AmountExcludingTax]    decimal(18,2),
    [TaxAmount]             decimal(18,2),
    [TransactionAmount]     decimal(18,2),
    [OutstandingBalance]    decimal(18,2),
    [FinalizationDate]      date,
    [IsFinalized]           bit,
    [LastEditedBy]          int,
    [LastEditedWhen]        datetime2(7)
) AS r;
GO
-- sales_customertransactions: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_customertransactions/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [CustomerTransactionID] int '$.CustomerTransactionID',
    [CustomerID]            int '$.CustomerID',
    [TransactionTypeID]     int '$.TransactionTypeID',
    [InvoiceID]             int '$.InvoiceID',
    [PaymentMethodID]       int '$.PaymentMethodID',
    [TransactionDate]       date '$.TransactionDate',
    [AmountExcludingTax]    decimal(18,2) '$.AmountExcludingTax',
    [TaxAmount]             decimal(18,2) '$.TaxAmount',
    [TransactionAmount]     decimal(18,2) '$.TransactionAmount',
    [OutstandingBalance]    decimal(18,2) '$.OutstandingBalance',
    [FinalizationDate]      date '$.FinalizationDate',
    [IsFinalized]           bit '$.IsFinalized',
    [LastEditedBy]          int '$.LastEditedBy',
    [LastEditedWhen]        datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_invoicelines: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_invoicelines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_invoicelines: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_invoicelines/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_invoicelines: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_invoicelines/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [InvoiceLineID]  int,
    [InvoiceID]      int,
    [StockItemID]    int,
    [Description]    varchar(8000),
    [PackageTypeID]  int,
    [Quantity]       int,
    [UnitPrice]      decimal(18,2),
    [TaxRate]        decimal(18,3),
    [TaxAmount]      decimal(18,2),
    [LineProfit]     decimal(18,2),
    [ExtendedPrice]  decimal(18,2),
    [LastEditedBy]   int,
    [LastEditedWhen] datetime2(7)
) AS r;
GO
-- sales_invoicelines: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_invoicelines/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [InvoiceLineID]  int '$.InvoiceLineID',
    [InvoiceID]      int '$.InvoiceID',
    [StockItemID]    int '$.StockItemID',
    [Description]    varchar(8000) '$.Description',
    [PackageTypeID]  int '$.PackageTypeID',
    [Quantity]       int '$.Quantity',
    [UnitPrice]      decimal(18,2) '$.UnitPrice',
    [TaxRate]        decimal(18,3) '$.TaxRate',
    [TaxAmount]      decimal(18,2) '$.TaxAmount',
    [LineProfit]     decimal(18,2) '$.LineProfit',
    [ExtendedPrice]  decimal(18,2) '$.ExtendedPrice',
    [LastEditedBy]   int '$.LastEditedBy',
    [LastEditedWhen] datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_invoices: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_invoices/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_invoices: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_invoices/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_invoices: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_invoices/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [InvoiceID]                   int,
    [CustomerID]                  int,
    [BillToCustomerID]            int,
    [OrderID]                     int,
    [DeliveryMethodID]            int,
    [ContactPersonID]             int,
    [AccountsPersonID]            int,
    [SalespersonPersonID]         int,
    [PackedByPersonID]            int,
    [InvoiceDate]                 date,
    [CustomerPurchaseOrderNumber] varchar(8000),
    [IsCreditNote]                bit,
    [CreditNoteReason]            varchar(8000),
    [Comments]                    varchar(8000),
    [DeliveryInstructions]        varchar(8000),
    [InternalComments]            varchar(8000),
    [TotalDryItems]               int,
    [TotalChillerItems]           int,
    [DeliveryRun]                 varchar(8000),
    [RunPosition]                 varchar(8000),
    [ReturnedDeliveryData]        varchar(8000),
    [ConfirmedDeliveryTime]       datetime2(7),
    [ConfirmedReceivedBy]         varchar(8000),
    [LastEditedBy]                int,
    [LastEditedWhen]              datetime2(7)
) AS r;
GO
-- sales_invoices: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_invoices/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [InvoiceID]                   int '$.InvoiceID',
    [CustomerID]                  int '$.CustomerID',
    [BillToCustomerID]            int '$.BillToCustomerID',
    [OrderID]                     int '$.OrderID',
    [DeliveryMethodID]            int '$.DeliveryMethodID',
    [ContactPersonID]             int '$.ContactPersonID',
    [AccountsPersonID]            int '$.AccountsPersonID',
    [SalespersonPersonID]         int '$.SalespersonPersonID',
    [PackedByPersonID]            int '$.PackedByPersonID',
    [InvoiceDate]                 date '$.InvoiceDate',
    [CustomerPurchaseOrderNumber] varchar(8000) '$.CustomerPurchaseOrderNumber',
    [IsCreditNote]                bit '$.IsCreditNote',
    [CreditNoteReason]            varchar(8000) '$.CreditNoteReason',
    [Comments]                    varchar(8000) '$.Comments',
    [DeliveryInstructions]        varchar(8000) '$.DeliveryInstructions',
    [InternalComments]            varchar(8000) '$.InternalComments',
    [TotalDryItems]               int '$.TotalDryItems',
    [TotalChillerItems]           int '$.TotalChillerItems',
    [DeliveryRun]                 varchar(8000) '$.DeliveryRun',
    [RunPosition]                 varchar(8000) '$.RunPosition',
    [ReturnedDeliveryData]        varchar(8000) '$.ReturnedDeliveryData',
    [ConfirmedDeliveryTime]       datetime2(7) '$.ConfirmedDeliveryTime',
    [ConfirmedReceivedBy]         varchar(8000) '$.ConfirmedReceivedBy',
    [LastEditedBy]                int '$.LastEditedBy',
    [LastEditedWhen]              datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_orderlines: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_orderlines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_orderlines: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_orderlines/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_orderlines: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_orderlines/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [OrderLineID]          int,
    [OrderID]              int,
    [StockItemID]          int,
    [Description]          varchar(8000),
    [PackageTypeID]        int,
    [Quantity]             int,
    [UnitPrice]            decimal(18,2),
    [TaxRate]              decimal(18,3),
    [PickedQuantity]       int,
    [PickingCompletedWhen] datetime2(7),
    [LastEditedBy]         int,
    [LastEditedWhen]       datetime2(7)
) AS r;
GO
-- sales_orderlines: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_orderlines/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [OrderLineID]          int '$.OrderLineID',
    [OrderID]              int '$.OrderID',
    [StockItemID]          int '$.StockItemID',
    [Description]          varchar(8000) '$.Description',
    [PackageTypeID]        int '$.PackageTypeID',
    [Quantity]             int '$.Quantity',
    [UnitPrice]            decimal(18,2) '$.UnitPrice',
    [TaxRate]              decimal(18,3) '$.TaxRate',
    [PickedQuantity]       int '$.PickedQuantity',
    [PickingCompletedWhen] datetime2(7) '$.PickingCompletedWhen',
    [LastEditedBy]         int '$.LastEditedBy',
    [LastEditedWhen]       datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_orders: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_orders: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_orders/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_orders: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_orders/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [OrderID]                     int,
    [CustomerID]                  int,
    [SalespersonPersonID]         int,
    [PickedByPersonID]            int,
    [ContactPersonID]             int,
    [BackorderOrderID]            int,
    [OrderDate]                   date,
    [ExpectedDeliveryDate]        date,
    [CustomerPurchaseOrderNumber] varchar(8000),
    [IsUndersupplyBackordered]    bit,
    [Comments]                    varchar(8000),
    [DeliveryInstructions]        varchar(8000),
    [InternalComments]            varchar(8000),
    [PickingCompletedWhen]        datetime2(7),
    [LastEditedBy]                int,
    [LastEditedWhen]              datetime2(7)
) AS r;
GO
-- sales_orders: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_orders/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [OrderID]                     int '$.OrderID',
    [CustomerID]                  int '$.CustomerID',
    [SalespersonPersonID]         int '$.SalespersonPersonID',
    [PickedByPersonID]            int '$.PickedByPersonID',
    [ContactPersonID]             int '$.ContactPersonID',
    [BackorderOrderID]            int '$.BackorderOrderID',
    [OrderDate]                   date '$.OrderDate',
    [ExpectedDeliveryDate]        date '$.ExpectedDeliveryDate',
    [CustomerPurchaseOrderNumber] varchar(8000) '$.CustomerPurchaseOrderNumber',
    [IsUndersupplyBackordered]    bit '$.IsUndersupplyBackordered',
    [Comments]                    varchar(8000) '$.Comments',
    [DeliveryInstructions]        varchar(8000) '$.DeliveryInstructions',
    [InternalComments]            varchar(8000) '$.InternalComments',
    [PickingCompletedWhen]        datetime2(7) '$.PickingCompletedWhen',
    [LastEditedBy]                int '$.LastEditedBy',
    [LastEditedWhen]              datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- sales_specialdeals: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_specialdeals/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- sales_specialdeals: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/sales_specialdeals/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- sales_specialdeals: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/sales_specialdeals/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [SpecialDealID]      int,
    [StockItemID]        int,
    [CustomerID]         int,
    [BuyingGroupID]      int,
    [CustomerCategoryID] int,
    [StockGroupID]       int,
    [DealDescription]    varchar(8000),
    [StartDate]          date,
    [EndDate]            date,
    [DiscountAmount]     decimal(18,2),
    [DiscountPercentage] decimal(18,3),
    [UnitPrice]          decimal(18,2),
    [LastEditedBy]       int,
    [LastEditedWhen]     datetime2(7)
) AS r;
GO
-- sales_specialdeals: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/sales_specialdeals/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [SpecialDealID]      int '$.SpecialDealID',
    [StockItemID]        int '$.StockItemID',
    [CustomerID]         int '$.CustomerID',
    [BuyingGroupID]      int '$.BuyingGroupID',
    [CustomerCategoryID] int '$.CustomerCategoryID',
    [StockGroupID]       int '$.StockGroupID',
    [DealDescription]    varchar(8000) '$.DealDescription',
    [StartDate]          date '$.StartDate',
    [EndDate]            date '$.EndDate',
    [DiscountAmount]     decimal(18,2) '$.DiscountAmount',
    [DiscountPercentage] decimal(18,3) '$.DiscountPercentage',
    [UnitPrice]          decimal(18,2) '$.UnitPrice',
    [LastEditedBy]       int '$.LastEditedBy',
    [LastEditedWhen]     datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- warehouse_coldroomtemperatures: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_coldroomtemperatures/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_coldroomtemperatures: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_coldroomtemperatures/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_coldroomtemperatures: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_coldroomtemperatures/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [ColdRoomTemperatureID] bigint,
    [ColdRoomSensorNumber]  int,
    [RecordedWhen]          datetime2(7),
    [Temperature]           decimal(10,2),
    [ValidFrom]             datetime2(7),
    [ValidTo]               datetime2(7)
) AS r;
GO
-- warehouse_coldroomtemperatures: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_coldroomtemperatures/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [ColdRoomTemperatureID] bigint '$.ColdRoomTemperatureID',
    [ColdRoomSensorNumber]  int '$.ColdRoomSensorNumber',
    [RecordedWhen]          datetime2(7) '$.RecordedWhen',
    [Temperature]           decimal(10,2) '$.Temperature',
    [ValidFrom]             datetime2(7) '$.ValidFrom',
    [ValidTo]               datetime2(7) '$.ValidTo'
) AS j;
GO
-- warehouse_colors: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_colors/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_colors: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_colors/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_colors: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_colors/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [ColorID]      int,
    [ColorName]    varchar(8000),
    [LastEditedBy] int,
    [ValidFrom]    datetime2(7),
    [ValidTo]      datetime2(7)
) AS r;
GO
-- warehouse_colors: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_colors/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [ColorID]      int '$.ColorID',
    [ColorName]    varchar(8000) '$.ColorName',
    [LastEditedBy] int '$.LastEditedBy',
    [ValidFrom]    datetime2(7) '$.ValidFrom',
    [ValidTo]      datetime2(7) '$.ValidTo'
) AS j;
GO
-- warehouse_packagetypes: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_packagetypes/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_packagetypes: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_packagetypes/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_packagetypes: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_packagetypes/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [PackageTypeID]   int,
    [PackageTypeName] varchar(8000),
    [LastEditedBy]    int,
    [ValidFrom]       datetime2(7),
    [ValidTo]         datetime2(7)
) AS r;
GO
-- warehouse_packagetypes: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_packagetypes/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [PackageTypeID]   int '$.PackageTypeID',
    [PackageTypeName] varchar(8000) '$.PackageTypeName',
    [LastEditedBy]    int '$.LastEditedBy',
    [ValidFrom]       datetime2(7) '$.ValidFrom',
    [ValidTo]         datetime2(7) '$.ValidTo'
) AS j;
GO
-- warehouse_stockgroups: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockgroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_stockgroups: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_stockgroups/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_stockgroups: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_stockgroups/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StockGroupID]   int,
    [StockGroupName] varchar(8000),
    [LastEditedBy]   int,
    [ValidFrom]      datetime2(7),
    [ValidTo]        datetime2(7)
) AS r;
GO
-- warehouse_stockgroups: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_stockgroups/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StockGroupID]   int '$.StockGroupID',
    [StockGroupName] varchar(8000) '$.StockGroupName',
    [LastEditedBy]   int '$.LastEditedBy',
    [ValidFrom]      datetime2(7) '$.ValidFrom',
    [ValidTo]        datetime2(7) '$.ValidTo'
) AS j;
GO
-- warehouse_stockitemholdings: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemholdings/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_stockitemholdings: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_stockitemholdings/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_stockitemholdings: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_stockitemholdings/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StockItemID]           int,
    [QuantityOnHand]        int,
    [BinLocation]           varchar(8000),
    [LastStocktakeQuantity] int,
    [LastCostPrice]         decimal(18,2),
    [ReorderLevel]          int,
    [TargetStockLevel]      int,
    [LastEditedBy]          int,
    [LastEditedWhen]        datetime2(7)
) AS r;
GO
-- warehouse_stockitemholdings: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_stockitemholdings/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StockItemID]           int '$.StockItemID',
    [QuantityOnHand]        int '$.QuantityOnHand',
    [BinLocation]           varchar(8000) '$.BinLocation',
    [LastStocktakeQuantity] int '$.LastStocktakeQuantity',
    [LastCostPrice]         decimal(18,2) '$.LastCostPrice',
    [ReorderLevel]          int '$.ReorderLevel',
    [TargetStockLevel]      int '$.TargetStockLevel',
    [LastEditedBy]          int '$.LastEditedBy',
    [LastEditedWhen]        datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- warehouse_stockitems: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitems/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_stockitems: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_stockitems/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_stockitems: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_stockitems/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StockItemID]            int,
    [StockItemName]          varchar(8000),
    [SupplierID]             int,
    [ColorID]                int,
    [UnitPackageID]          int,
    [OuterPackageID]         int,
    [Brand]                  varchar(8000),
    [Size]                   varchar(8000),
    [LeadTimeDays]           int,
    [QuantityPerOuter]       int,
    [IsChillerStock]         bit,
    [Barcode]                varchar(8000),
    [TaxRate]                decimal(18,3),
    [UnitPrice]              decimal(18,2),
    [RecommendedRetailPrice] decimal(18,2),
    [TypicalWeightPerUnit]   decimal(18,3),
    [MarketingComments]      varchar(8000),
    [InternalComments]       varchar(8000),
    [Photo]                  varbinary(8000),
    [CustomFields]           varchar(8000),
    [Tags]                   varchar(8000),
    [SearchDetails]          varchar(8000),
    [LastEditedBy]           int,
    [ValidFrom]              datetime2(7),
    [ValidTo]                datetime2(7)
) AS r;
GO
-- warehouse_stockitems: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_stockitems/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StockItemID]            int '$.StockItemID',
    [StockItemName]          varchar(8000) '$.StockItemName',
    [SupplierID]             int '$.SupplierID',
    [ColorID]                int '$.ColorID',
    [UnitPackageID]          int '$.UnitPackageID',
    [OuterPackageID]         int '$.OuterPackageID',
    [Brand]                  varchar(8000) '$.Brand',
    [Size]                   varchar(8000) '$.Size',
    [LeadTimeDays]           int '$.LeadTimeDays',
    [QuantityPerOuter]       int '$.QuantityPerOuter',
    [IsChillerStock]         bit '$.IsChillerStock',
    [Barcode]                varchar(8000) '$.Barcode',
    [TaxRate]                decimal(18,3) '$.TaxRate',
    [UnitPrice]              decimal(18,2) '$.UnitPrice',
    [RecommendedRetailPrice] decimal(18,2) '$.RecommendedRetailPrice',
    [TypicalWeightPerUnit]   decimal(18,3) '$.TypicalWeightPerUnit',
    [MarketingComments]      varchar(8000) '$.MarketingComments',
    [InternalComments]       varchar(8000) '$.InternalComments',
    [Photo]                  varbinary(8000) '$.Photo',
    [CustomFields]           varchar(8000) '$.CustomFields',
    [Tags]                   varchar(8000) '$.Tags',
    [SearchDetails]          varchar(8000) '$.SearchDetails',
    [LastEditedBy]           int '$.LastEditedBy',
    [ValidFrom]              datetime2(7) '$.ValidFrom',
    [ValidTo]                datetime2(7) '$.ValidTo'
) AS j;
GO
-- warehouse_stockitemstockgroups: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemstockgroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_stockitemstockgroups: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_stockitemstockgroups/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_stockitemstockgroups: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_stockitemstockgroups/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StockItemStockGroupID] int,
    [StockItemID]           int,
    [StockGroupID]          int,
    [LastEditedBy]          int,
    [LastEditedWhen]        datetime2(7)
) AS r;
GO
-- warehouse_stockitemstockgroups: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_stockitemstockgroups/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StockItemStockGroupID] int '$.StockItemStockGroupID',
    [StockItemID]           int '$.StockItemID',
    [StockGroupID]          int '$.StockGroupID',
    [LastEditedBy]          int '$.LastEditedBy',
    [LastEditedWhen]        datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- warehouse_stockitemtransactions: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemtransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_stockitemtransactions: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_stockitemtransactions/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_stockitemtransactions: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_stockitemtransactions/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [StockItemTransactionID]  int,
    [StockItemID]             int,
    [TransactionTypeID]       int,
    [CustomerID]              int,
    [InvoiceID]               int,
    [SupplierID]              int,
    [PurchaseOrderID]         int,
    [TransactionOccurredWhen] datetime2(7),
    [Quantity]                decimal(18,3),
    [LastEditedBy]            int,
    [LastEditedWhen]          datetime2(7)
) AS r;
GO
-- warehouse_stockitemtransactions: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_stockitemtransactions/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [StockItemTransactionID]  int '$.StockItemTransactionID',
    [StockItemID]             int '$.StockItemID',
    [TransactionTypeID]       int '$.TransactionTypeID',
    [CustomerID]              int '$.CustomerID',
    [InvoiceID]               int '$.InvoiceID',
    [SupplierID]              int '$.SupplierID',
    [PurchaseOrderID]         int '$.PurchaseOrderID',
    [TransactionOccurredWhen] datetime2(7) '$.TransactionOccurredWhen',
    [Quantity]                decimal(18,3) '$.Quantity',
    [LastEditedBy]            int '$.LastEditedBy',
    [LastEditedWhen]          datetime2(7) '$.LastEditedWhen'
) AS j;
GO
-- warehouse_vehicletemperatures: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_vehicletemperatures/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- warehouse_vehicletemperatures: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/delta/warehouse_vehicletemperatures/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- warehouse_vehicletemperatures: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'wwi/base/csv/warehouse_vehicletemperatures/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [VehicleTemperatureID] bigint,
    [VehicleRegistration]  varchar(8000),
    [ChillerSensorNumber]  int,
    [RecordedWhen]         datetime2(7),
    [Temperature]          decimal(10,2),
    [FullSensorData]       varchar(8000),
    [IsCompressed]         bit,
    [CompressedSensorData] varbinary(8000)
) AS r;
GO
-- warehouse_vehicletemperatures: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'wwi/base/json/warehouse_vehicletemperatures/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [VehicleTemperatureID] bigint '$.VehicleTemperatureID',
    [VehicleRegistration]  varchar(8000) '$.VehicleRegistration',
    [ChillerSensorNumber]  int '$.ChillerSensorNumber',
    [RecordedWhen]         datetime2(7) '$.RecordedWhen',
    [Temperature]          decimal(10,2) '$.Temperature',
    [FullSensorData]       varchar(8000) '$.FullSensorData',
    [IsCompressed]         bit '$.IsCompressed',
    [CompressedSensorData] varbinary(8000) '$.CompressedSensorData'
) AS j;
GO
-- Database views:
CREATE SCHEMA [wwi];
GO

CREATE OR ALTER VIEW [wwi].[application_cities] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_cities/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_countries] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_countries/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_deliverymethods] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_deliverymethods/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_paymentmethods] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_paymentmethods/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_people] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_people/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_stateprovinces] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_stateprovinces/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_systemparameters] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_systemparameters/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[application_transactiontypes] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/application_transactiontypes/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[purchasing_purchaseorderlines] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_purchaseorderlines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[purchasing_purchaseorders] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_purchaseorders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[purchasing_suppliercategories] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliercategories/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[purchasing_suppliers] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliers/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[purchasing_suppliertransactions] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/purchasing_suppliertransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_buyinggroups] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_buyinggroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_customercategories] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customercategories/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_customers] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customers/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_customertransactions] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_customertransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_invoicelines] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_invoicelines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_invoices] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_invoices/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_orderlines] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_orderlines/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_orders] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[sales_specialdeals] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/sales_specialdeals/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_coldroomtemperatures] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_coldroomtemperatures/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_colors] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_colors/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_packagetypes] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_packagetypes/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_stockgroups] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockgroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_stockitemholdings] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemholdings/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_stockitems] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitems/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_stockitemstockgroups] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemstockgroups/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_stockitemtransactions] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_stockitemtransactions/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [wwi].[warehouse_vehicletemperatures] AS
SELECT * FROM OPENROWSET(
    BULK 'wwi/base/parquet/warehouse_vehicletemperatures/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
