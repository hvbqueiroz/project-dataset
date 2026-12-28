/* =============================================================================
   Project Dataset - PolyBase coverage test (Step 2)
   Runs unchanged on SQL Server 2025 and Azure SQL Database.

   For every dataset x table x format x storage endpoint it:
     1. counts rows with OPENROWSET and compares them with the generator's
        manifest (the expected counts below), and
     2. materializes 5 full rows, so every column is actually read
        (a count alone can succeed without decoding values, e.g. timestamps).
   Results go to pd.test_results; the last queries print the matrix.

   Storage (anonymous, read-only):
     abs : https://projectdataset.blob.core.windows.net/datasets
     adls: https://projectdataset.dfs.core.windows.net/datasets
   Syntax follows what passed in SQL-File-Detection-Tool certification runs
   (2026-08-31) on both platforms.

   Cost note: a full run reads about 2.3 GB per endpoint. From outside Azure
   that is billed as egress to the storage owner (first 100 GB/month free).
   Use the filters below to run a subset.
   ============================================================================= */
SET NOCOUNT ON;
GO

-- ---- 0. SQL Server only: enable PolyBase (needs sysadmin; no restart) ------
-- Azure SQL rejects RECONFIGURE at compile time, even in an unexecuted IF.
IF CAST(SERVERPROPERTY('EngineEdition') AS int) <> 5
    EXEC (N'IF EXISTS (SELECT 1 FROM sys.configurations
                      WHERE name = ''polybase enabled'' AND value_in_use = 0)
            BEGIN
                EXEC sp_configure ''polybase enabled'', 1;
                RECONFIGURE;
            END');
GO

-- ---- 1. Schema and anonymous data sources (no credential, no master key) ---
IF SCHEMA_ID('pd') IS NULL EXEC (N'CREATE SCHEMA pd');
GO
IF NOT EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = 'pd_abs')
    EXEC (N'CREATE EXTERNAL DATA SOURCE pd_abs
            WITH (LOCATION = ''abs://datasets@projectdataset.blob.core.windows.net'')');
IF NOT EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = 'pd_adls')
    EXEC (N'CREATE EXTERNAL DATA SOURCE pd_adls
            WITH (LOCATION = ''adls://datasets@projectdataset.dfs.core.windows.net'')');
GO

-- ---- 2. Expected row counts (from each dataset's manifest.json) ------------
DROP TABLE IF EXISTS pd.expected_rows;
CREATE TABLE pd.expected_rows (
    dataset    varchar(20) NOT NULL,
    size       varchar(10) NOT NULL,
    table_name sysname     NOT NULL,
    expected   bigint      NOT NULL,
    PRIMARY KEY (dataset, table_name)
);
INSERT pd.expected_rows (dataset, size, table_name, expected) VALUES
    ('tpch', 'sf0.1', 'region',             5),
    ('tpch', 'sf0.1', 'nation',            25),
    ('tpch', 'sf0.1', 'customer',      15000),
    ('tpch', 'sf0.1', 'orders',       150000),
    ('tpch', 'sf0.1', 'lineitem',     600572),
    ('tpch', 'sf0.1', 'part',          20000),
    ('tpch', 'sf0.1', 'supplier',       1000),
    ('tpch', 'sf0.1', 'partsupp',      80000),
    ('contoso', '1m', 'currencyexchange', 100450),
    ('contoso', '1m', 'customer',         104990),
    ('contoso', '1m', 'date',               4018),
    ('contoso', '1m', 'orderrows',       2349091),
    ('contoso', '1m', 'orders',           980666),
    ('contoso', '1m', 'product',            2517),
    ('contoso', '1m', 'sales',           2349091),
    ('contoso', '1m', 'store',                74),
    ('wwi', 'base', 'application_cities', 37940),
    ('wwi', 'base', 'application_countries', 190),
    ('wwi', 'base', 'application_deliverymethods', 10),
    ('wwi', 'base', 'application_paymentmethods', 4),
    ('wwi', 'base', 'application_people', 1111),
    ('wwi', 'base', 'application_stateprovinces', 53),
    ('wwi', 'base', 'application_systemparameters', 1),
    ('wwi', 'base', 'application_transactiontypes', 13),
    ('wwi', 'base', 'purchasing_purchaseorderlines', 8367),
    ('wwi', 'base', 'purchasing_purchaseorders', 2074),
    ('wwi', 'base', 'purchasing_suppliercategories', 9),
    ('wwi', 'base', 'purchasing_suppliers', 13),
    ('wwi', 'base', 'purchasing_suppliertransactions', 2438),
    ('wwi', 'base', 'sales_buyinggroups', 2),
    ('wwi', 'base', 'sales_customercategories', 8),
    ('wwi', 'base', 'sales_customers', 663),
    ('wwi', 'base', 'sales_customertransactions', 97147),
    ('wwi', 'base', 'sales_invoicelines', 228265),
    ('wwi', 'base', 'sales_invoices', 70510),
    ('wwi', 'base', 'sales_orderlines', 231412),
    ('wwi', 'base', 'sales_orders', 73595),
    ('wwi', 'base', 'sales_specialdeals', 2),
    ('wwi', 'base', 'warehouse_coldroomtemperatures', 4),
    ('wwi', 'base', 'warehouse_colors', 36),
    ('wwi', 'base', 'warehouse_packagetypes', 14),
    ('wwi', 'base', 'warehouse_stockgroups', 10),
    ('wwi', 'base', 'warehouse_stockitemholdings', 227),
    ('wwi', 'base', 'warehouse_stockitems', 227),
    ('wwi', 'base', 'warehouse_stockitemstockgroups', 442),
    ('wwi', 'base', 'warehouse_stockitemtransactions', 236667),
    ('wwi', 'base', 'warehouse_vehicletemperatures', 65998),
    ('finance', 'small', 'exchange', 8),
    ('finance', 'small', 'security', 500),
    ('finance', 'small', 'account', 20000),
    ('finance', 'small', 'daily_price', 261000),
    ('finance', 'small', 'quote', 6525000),
    ('finance', 'small', 'trade', 5220000),
    ('iot', 'small', 'site', 20),
    ('iot', 'small', 'device_model', 15),
    ('iot', 'small', 'device', 1000),
    ('iot', 'small', 'reading', 16636997),
    ('iot', 'small', 'alert', 86888),
    ('iot', 'small', 'maintenance', 1883);
GO

IF OBJECT_ID('pd.test_results') IS NULL
    CREATE TABLE pd.test_results (
        run_id         uniqueidentifier NOT NULL,
        tested_at      datetime2(0)     NOT NULL DEFAULT SYSUTCDATETIME(),
        platform       nvarchar(128)    NOT NULL,
        product_build  nvarchar(128)    NOT NULL,
        data_source    sysname          NOT NULL,
        dataset        varchar(20)      NOT NULL,
        table_name     sysname          NOT NULL,
        file_format    varchar(10)      NOT NULL,
        expected       bigint           NOT NULL,
        rows_read      bigint           NULL,
        count_error    nvarchar(2048)   NULL,
        sample_error   nvarchar(2048)   NULL,
        count_ms       int              NULL,
        statement_text nvarchar(max)    NOT NULL
    );
GO

-- ---- 3. Run the matrix -----------------------------------------------------
-- Blob (pd_abs) only by default. Add pd_adls to retest ADLS: on Azure SQL Database it
-- authenticates as the signed-in Entra user (see README.md and the website's What works where page).
DECLARE @only_sources  nvarchar(200) = N'pd_abs';
DECLARE @only_formats  nvarchar(200) = N'csv,parquet,json,delta';
DECLARE @only_datasets nvarchar(200) = N'tpch,contoso,wwi';

DECLARE @run_id   uniqueidentifier = NEWID();
DECLARE @platform nvarchar(128) =
    CASE WHEN CAST(SERVERPROPERTY('EngineEdition') AS int) = 5
         THEN N'Azure SQL Database'
         ELSE N'SQL Server ' + CAST(SERVERPROPERTY('ProductMajorVersion') AS nvarchar(10)) END;
DECLARE @build nvarchar(128) = CAST(SERVERPROPERTY('ProductVersion') AS nvarchar(128));

DECLARE @src sysname, @ds varchar(20), @size varchar(10), @tbl sysname,
        @fmt varchar(10), @expected bigint;
DECLARE @path nvarchar(400), @from nvarchar(max), @where nvarchar(200),
        @sql nvarchar(max), @n bigint, @err nvarchar(2048), @serr nvarchar(2048),
        @t0 datetime2(7), @ms int;

DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT s.value, e.dataset, e.size, e.table_name, f.value, e.expected
    FROM pd.expected_rows AS e
    CROSS JOIN STRING_SPLIT(@only_sources, ',') AS s
    CROSS JOIN STRING_SPLIT(@only_formats, ',') AS f
    WHERE e.dataset IN (SELECT value FROM STRING_SPLIT(@only_datasets, ','))
    ORDER BY s.value, e.dataset, f.value, e.table_name;
OPEN c;
FETCH NEXT FROM c INTO @src, @ds, @size, @tbl, @fmt, @expected;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @path  = CONCAT(@ds, '/', @size, '/', @fmt, '/', @tbl, '/');
    SET @where = N'';
    SET @from  = CASE @fmt
        WHEN 'parquet' THEN CONCAT(N'OPENROWSET(BULK ''', @path, N'*.parquet'', DATA_SOURCE = ''', @src,
                                   N''', FORMAT = ''PARQUET'') AS r')
        WHEN 'delta'   THEN CONCAT(N'OPENROWSET(BULK ''', @path, N''', DATA_SOURCE = ''', @src,
                                   N''', FORMAT = ''DELTA'') AS r')
        -- CSV: frame each data line as one value; this tests file access and row
        -- framing. Typed parsing of CSV is covered by the Parquet views script.
        WHEN 'csv'     THEN CONCAT(N'OPENROWSET(BULK ''', @path, N'*.csv'', DATA_SOURCE = ''', @src,
                                   N''', FORMAT = ''CSV'', FIRSTROW = 2, FIELDTERMINATOR = ''0x0b'',',
                                   N' FIELDQUOTE = ''0x0b'', ROWTERMINATOR = ''0x0a'', CODEPAGE = ''65001'')',
                                   N' WITH (line nvarchar(max)) AS r')
        -- Newline-delimited JSON: no FORMAT = 'JSON' in PolyBase; frame one
        -- document per line and count only lines that parse as JSON.
        WHEN 'json'    THEN CONCAT(N'OPENROWSET(BULK ''', @path, N'*.json'', DATA_SOURCE = ''', @src,
                                   N''', FORMAT = ''CSV'', FIELDTERMINATOR = ''0x0b'',',
                                   N' FIELDQUOTE = ''0x0b'', ROWTERMINATOR = ''0x0a'', CODEPAGE = ''65001'')',
                                   N' WITH (doc nvarchar(max)) AS r')
    END;
    IF @fmt = 'json' SET @where = N' WHERE ISJSON(r.doc) = 1';

    SELECT @n = NULL, @err = NULL, @serr = NULL, @ms = NULL;

    SET @sql = N'SELECT @n = COUNT_BIG(*) FROM ' + @from + @where + N';';
    SET @t0 = SYSDATETIME();
    BEGIN TRY
        EXEC sp_executesql @sql, N'@n bigint OUTPUT', @n = @n OUTPUT;
        SET @ms = DATEDIFF(millisecond, @t0, SYSDATETIME());
    END TRY
    BEGIN CATCH
        SET @err = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE());
    END CATCH;

    BEGIN TRY
        EXEC (N'SELECT TOP (5) * INTO #probe FROM ' + @from + N';');
    END TRY
    BEGIN CATCH
        SET @serr = CONCAT(ERROR_NUMBER(), N': ', ERROR_MESSAGE());
    END CATCH;

    INSERT pd.test_results (run_id, platform, product_build, data_source, dataset, table_name,
                            file_format, expected, rows_read, count_error, sample_error,
                            count_ms, statement_text)
    VALUES (@run_id, @platform, @build, @src, @ds, @tbl, @fmt, @expected, @n, @err, @serr,
            @ms, @sql);

    RAISERROR('%s %s %s %s done', 0, 1, @src, @ds, @fmt, @tbl) WITH NOWAIT;
    FETCH NEXT FROM c INTO @src, @ds, @size, @tbl, @fmt, @expected;
END
CLOSE c; DEALLOCATE c;

-- ---- 4. Results --------------------------------------------------------------
-- PASS = exact row count and 5 full rows read. WARN = read but count differs,
-- or count OK but reading values failed. FAIL = could not read.
;WITH r AS (
    SELECT *,
           status = CASE
               WHEN count_error IS NOT NULL THEN 'FAIL'
               WHEN rows_read <> expected   THEN 'WARN count'
               WHEN sample_error IS NOT NULL THEN 'WARN values'
               ELSE 'PASS' END
    FROM pd.test_results WHERE run_id = @run_id
)
SELECT platform, data_source, dataset, table_name,
       csv     = MAX(CASE WHEN file_format = 'csv'     THEN status END),
       parquet = MAX(CASE WHEN file_format = 'parquet' THEN status END),
       json    = MAX(CASE WHEN file_format = 'json'    THEN status END),
       delta   = MAX(CASE WHEN file_format = 'delta'   THEN status END)
FROM r
GROUP BY platform, data_source, dataset, table_name
ORDER BY data_source, dataset, table_name;

-- Summary per endpoint x format
SELECT platform, data_source, dataset, file_format,
       tables = COUNT(*),
       pass   = SUM(CASE WHEN count_error IS NULL AND sample_error IS NULL
                              AND rows_read = expected THEN 1 ELSE 0 END),
       total_seconds = SUM(count_ms) / 1000.0
FROM pd.test_results WHERE run_id = @run_id
GROUP BY platform, data_source, dataset, file_format
ORDER BY data_source, dataset, file_format;

-- Distinct errors (paste these into RESULTS.md)
SELECT data_source, dataset, file_format,
       error = COALESCE(count_error, sample_error),
       tables = STRING_AGG(CAST(table_name AS nvarchar(max)), ', ')
FROM pd.test_results
WHERE run_id = @run_id AND (count_error IS NOT NULL OR sample_error IS NOT NULL
                            OR rows_read <> expected)
GROUP BY data_source, dataset, file_format, COALESCE(count_error, sample_error)
ORDER BY data_source, dataset, file_format;
GO
