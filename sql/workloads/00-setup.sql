-- Public Parquet setup. Requires pd_abs. Do not execute for an offline comparison.

IF NOT EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = 'pd_abs')

    THROW 50000, 'Create the pd_abs external data source before running this setup.', 1;

GO

IF SCHEMA_ID(N'tpch') IS NULL EXEC (N'CREATE SCHEMA [tpch]');

GO

CREATE OR ALTER VIEW [tpch].[region] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/region/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[nation] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/nation/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[customer] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/customer/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[orders] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/orders/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[lineitem] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/lineitem/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[part] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/part/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[supplier] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/supplier/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [tpch].[partsupp] AS
SELECT * FROM OPENROWSET(BULK 'tpch/sf0.1/parquet/partsupp/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

IF SCHEMA_ID(N'contoso') IS NULL EXEC (N'CREATE SCHEMA [contoso]');

GO

CREATE OR ALTER VIEW [contoso].[currencyexchange] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/currencyexchange/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[customer] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/customer/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[date] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/date/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[orderrows] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/orderrows/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[orders] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/orders/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[product] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/product/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[sales] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/sales/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [contoso].[store] AS
SELECT * FROM OPENROWSET(BULK 'contoso/1m/parquet/store/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

IF SCHEMA_ID(N'wwi') IS NULL EXEC (N'CREATE SCHEMA [wwi]');

GO

CREATE OR ALTER VIEW [wwi].[application_cities] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_cities/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [CityID] int,
    [CityName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [StateProvinceID] int,
    [Location] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LatestRecordedPopulation] bigint,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_countries] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_countries/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [CountryID] int,
    [CountryName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [FormalName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsoAlpha3Code] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsoNumericCode] int,
    [CountryType] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LatestRecordedPopulation] bigint,
    [Continent] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Region] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Subregion] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Border] varchar(max) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_deliverymethods] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_deliverymethods/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [DeliveryMethodID] int,
    [DeliveryMethodName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_paymentmethods] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_paymentmethods/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [PaymentMethodID] int,
    [PaymentMethodName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_people] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_people/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [PersonID] int,
    [FullName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PreferredName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [SearchName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsPermittedToLogon] bit,
    [LogonName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsExternalLogonProvider] bit,
    [HashedPassword] varbinary(max),
    [IsSystemUser] bit,
    [IsEmployee] bit,
    [IsSalesperson] bit,
    [UserPreferences] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PhoneNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [FaxNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [EmailAddress] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Photo] varbinary(max),
    [CustomFields] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [OtherLanguages] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_stateprovinces] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_stateprovinces/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StateProvinceID] int,
    [StateProvinceCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [StateProvinceName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [CountryID] int,
    [SalesTerritory] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Border] varchar(max) COLLATE Latin1_General_100_BIN2_UTF8,
    [LatestRecordedPopulation] bigint,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_systemparameters] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_systemparameters/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [SystemParameterID] int,
    [DeliveryAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryCityID] int,
    [DeliveryPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryLocation] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalCityID] int,
    [PostalPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [ApplicationSettings] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[application_transactiontypes] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/application_transactiontypes/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [TransactionTypeID] int,
    [TransactionTypeName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[purchasing_purchaseorderlines] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/purchasing_purchaseorderlines/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [PurchaseOrderLineID] int,
    [PurchaseOrderID] int,
    [StockItemID] int,
    [OrderedOuters] int,
    [Description] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [ReceivedOuters] int,
    [PackageTypeID] int,
    [ExpectedUnitPricePerOuter] DECIMAL(18,2),
    [LastReceiptDate] date,
    [IsOrderLineFinalized] bit,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[purchasing_purchaseorders] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/purchasing_purchaseorders/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [PurchaseOrderID] int,
    [SupplierID] int,
    [OrderDate] date,
    [DeliveryMethodID] int,
    [ContactPersonID] int,
    [ExpectedDeliveryDate] date,
    [SupplierReference] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsOrderFinalized] bit,
    [Comments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [InternalComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[purchasing_suppliercategories] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/purchasing_suppliercategories/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [SupplierCategoryID] int,
    [SupplierCategoryName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[purchasing_suppliers] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/purchasing_suppliers/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [SupplierID] int,
    [SupplierName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [SupplierCategoryID] int,
    [PrimaryContactPersonID] int,
    [AlternateContactPersonID] int,
    [DeliveryMethodID] int,
    [DeliveryCityID] int,
    [PostalCityID] int,
    [SupplierReference] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BankAccountName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BankAccountBranch] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BankAccountCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BankAccountNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BankInternationalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PaymentDays] int,
    [InternalComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PhoneNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [FaxNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [WebsiteURL] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryLocation] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[purchasing_suppliertransactions] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/purchasing_suppliertransactions/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [SupplierTransactionID] int,
    [SupplierID] int,
    [TransactionTypeID] int,
    [PurchaseOrderID] int,
    [PaymentMethodID] int,
    [SupplierInvoiceNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [TransactionDate] date,
    [AmountExcludingTax] DECIMAL(18,2),
    [TaxAmount] DECIMAL(18,2),
    [TransactionAmount] DECIMAL(18,2),
    [OutstandingBalance] DECIMAL(18,2),
    [FinalizationDate] date,
    [IsFinalized] bit,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_buyinggroups] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_buyinggroups/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [BuyingGroupID] int,
    [BuyingGroupName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_customercategories] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_customercategories/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [CustomerCategoryID] int,
    [CustomerCategoryName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_customers] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_customers/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [CustomerID] int,
    [CustomerName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [BillToCustomerID] int,
    [CustomerCategoryID] int,
    [BuyingGroupID] int,
    [PrimaryContactPersonID] int,
    [AlternateContactPersonID] int,
    [DeliveryMethodID] int,
    [DeliveryCityID] int,
    [PostalCityID] int,
    [CreditLimit] DECIMAL(18,2),
    [AccountOpenedDate] date,
    [StandardDiscountPercentage] DECIMAL(18,3),
    [IsStatementSent] bit,
    [IsOnCreditHold] bit,
    [PaymentDays] int,
    [PhoneNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [FaxNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryRun] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [RunPosition] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [WebsiteURL] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryLocation] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine1] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalAddressLine2] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PostalPostalCode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_customertransactions] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_customertransactions/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [CustomerTransactionID] int,
    [CustomerID] int,
    [TransactionTypeID] int,
    [InvoiceID] int,
    [PaymentMethodID] int,
    [TransactionDate] date,
    [AmountExcludingTax] DECIMAL(18,2),
    [TaxAmount] DECIMAL(18,2),
    [TransactionAmount] DECIMAL(18,2),
    [OutstandingBalance] DECIMAL(18,2),
    [FinalizationDate] date,
    [IsFinalized] bit,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_invoicelines] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_invoicelines/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [InvoiceLineID] int,
    [InvoiceID] int,
    [StockItemID] int,
    [Description] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PackageTypeID] int,
    [Quantity] int,
    [UnitPrice] DECIMAL(18,2),
    [TaxRate] DECIMAL(18,3),
    [TaxAmount] DECIMAL(18,2),
    [LineProfit] DECIMAL(18,2),
    [ExtendedPrice] DECIMAL(18,2),
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_invoices] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_invoices/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [InvoiceID] int,
    [CustomerID] int,
    [BillToCustomerID] int,
    [OrderID] int,
    [DeliveryMethodID] int,
    [ContactPersonID] int,
    [AccountsPersonID] int,
    [SalespersonPersonID] int,
    [PackedByPersonID] int,
    [InvoiceDate] date,
    [CustomerPurchaseOrderNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsCreditNote] bit,
    [CreditNoteReason] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Comments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryInstructions] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [InternalComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [TotalDryItems] int,
    [TotalChillerItems] int,
    [DeliveryRun] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [RunPosition] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [ReturnedDeliveryData] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [ConfirmedDeliveryTime] datetime2(6),
    [ConfirmedReceivedBy] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_orderlines] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_orderlines/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [OrderLineID] int,
    [OrderID] int,
    [StockItemID] int,
    [Description] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PackageTypeID] int,
    [Quantity] int,
    [UnitPrice] DECIMAL(18,2),
    [TaxRate] DECIMAL(18,3),
    [PickedQuantity] int,
    [PickingCompletedWhen] datetime2(6),
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_orders] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_orders/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [OrderID] int,
    [CustomerID] int,
    [SalespersonPersonID] int,
    [PickedByPersonID] int,
    [ContactPersonID] int,
    [BackorderOrderID] int,
    [OrderDate] date,
    [ExpectedDeliveryDate] date,
    [CustomerPurchaseOrderNumber] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsUndersupplyBackordered] bit,
    [Comments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [DeliveryInstructions] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [InternalComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [PickingCompletedWhen] datetime2(6),
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[sales_specialdeals] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/sales_specialdeals/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [SpecialDealID] int,
    [StockItemID] int,
    [CustomerID] int,
    [BuyingGroupID] int,
    [CustomerCategoryID] int,
    [StockGroupID] int,
    [DealDescription] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [StartDate] date,
    [EndDate] date,
    [DiscountAmount] DECIMAL(18,2),
    [DiscountPercentage] DECIMAL(18,3),
    [UnitPrice] DECIMAL(18,2),
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_coldroomtemperatures] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_coldroomtemperatures/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [ColdRoomTemperatureID] bigint,
    [ColdRoomSensorNumber] int,
    [RecordedWhen] datetime2(6),
    [Temperature] DECIMAL(10,2),
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_colors] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_colors/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [ColorID] int,
    [ColorName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_packagetypes] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_packagetypes/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [PackageTypeID] int,
    [PackageTypeName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_stockgroups] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_stockgroups/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StockGroupID] int,
    [StockGroupName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_stockitemholdings] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_stockitemholdings/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StockItemID] int,
    [QuantityOnHand] int,
    [BinLocation] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastStocktakeQuantity] int,
    [LastCostPrice] DECIMAL(18,2),
    [ReorderLevel] int,
    [TargetStockLevel] int,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_stockitems] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_stockitems/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StockItemID] int,
    [StockItemName] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [SupplierID] int,
    [ColorID] int,
    [UnitPackageID] int,
    [OuterPackageID] int,
    [Brand] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Size] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LeadTimeDays] int,
    [QuantityPerOuter] int,
    [IsChillerStock] bit,
    [Barcode] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [TaxRate] DECIMAL(18,3),
    [UnitPrice] DECIMAL(18,2),
    [RecommendedRetailPrice] DECIMAL(18,2),
    [TypicalWeightPerUnit] DECIMAL(18,3),
    [MarketingComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [InternalComments] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Photo] varbinary(max),
    [CustomFields] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [Tags] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [SearchDetails] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [LastEditedBy] int,
    [ValidFrom] datetime2(6),
    [ValidTo] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_stockitemstockgroups] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_stockitemstockgroups/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StockItemStockGroupID] int,
    [StockItemID] int,
    [StockGroupID] int,
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_stockitemtransactions] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_stockitemtransactions/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [StockItemTransactionID] int,
    [StockItemID] int,
    [TransactionTypeID] int,
    [CustomerID] int,
    [InvoiceID] int,
    [SupplierID] int,
    [PurchaseOrderID] int,
    [TransactionOccurredWhen] datetime2(6),
    [Quantity] DECIMAL(18,3),
    [LastEditedBy] int,
    [LastEditedWhen] datetime2(6)
) AS r;

GO

CREATE OR ALTER VIEW [wwi].[warehouse_vehicletemperatures] AS
SELECT * FROM OPENROWSET(BULK 'wwi/base/parquet/warehouse_vehicletemperatures/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') WITH (
    [VehicleTemperatureID] bigint,
    [VehicleRegistration] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [ChillerSensorNumber] int,
    [RecordedWhen] datetime2(6),
    [Temperature] DECIMAL(10,2),
    [FullSensorData] varchar(8000) COLLATE Latin1_General_100_BIN2_UTF8,
    [IsCompressed] bit,
    [CompressedSensorData] varbinary(max)
) AS r;

GO

IF SCHEMA_ID(N'finance') IS NULL EXEC (N'CREATE SCHEMA [finance]');

GO

CREATE OR ALTER VIEW [finance].[exchange] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/exchange/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [finance].[security] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/security/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [finance].[account] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/account/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [finance].[daily_price] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/daily_price/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [finance].[quote] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/quote/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [finance].[trade] AS
SELECT * FROM OPENROWSET(BULK 'finance/small/parquet/trade/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

IF SCHEMA_ID(N'iot') IS NULL EXEC (N'CREATE SCHEMA [iot]');

GO

CREATE OR ALTER VIEW [iot].[site] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/site/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [iot].[device_model] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/device_model/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [iot].[device] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/device/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [iot].[reading] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/reading/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [iot].[alert] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/alert/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

CREATE OR ALTER VIEW [iot].[maintenance] AS
SELECT * FROM OPENROWSET(BULK 'iot/small/parquet/maintenance/*.parquet', DATA_SOURCE = 'pd_abs', FORMAT = 'PARQUET') AS r;

GO

DECLARE @include_synthea bit = 0; -- Enable only after the Synthea files are published.

IF @include_synthea = 1

BEGIN

    IF SCHEMA_ID(N'synthea') IS NULL EXEC (N'CREATE SCHEMA [synthea]');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[allergies] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/allergies/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[careplans] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/careplans/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[claims] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/claims/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[claims_transactions] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/claims_transactions/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[conditions] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/conditions/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[devices] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/devices/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[encounters] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/encounters/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[imaging_studies] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/imaging_studies/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[immunizations] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/immunizations/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[medications] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/medications/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[observations] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/observations/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[organizations] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/organizations/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[patients] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/patients/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[payer_transitions] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/payer_transitions/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[payers] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/payers/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[procedures] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/procedures/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[providers] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/providers/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

    EXEC (N'CREATE OR ALTER VIEW [synthea].[supplies] AS
SELECT * FROM OPENROWSET(BULK ''synthea/small/parquet/supplies/*.parquet'', DATA_SOURCE = ''pd_abs'', FORMAT = ''PARQUET'') AS r;');

END;

GO
