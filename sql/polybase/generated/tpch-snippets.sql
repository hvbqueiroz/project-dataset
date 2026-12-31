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
-- region: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/region/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- region: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/region/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- region: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/region/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [r_regionkey] int,
    [r_name]      varchar(8000),
    [r_comment]   varchar(8000)
) AS r;
GO
-- region: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/region/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [r_regionkey] int '$.r_regionkey',
    [r_name]      varchar(8000) '$.r_name',
    [r_comment]   varchar(8000) '$.r_comment'
) AS j;
GO
-- nation: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/nation/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- nation: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/nation/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- nation: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/nation/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [n_nationkey] int,
    [n_name]      varchar(8000),
    [n_regionkey] int,
    [n_comment]   varchar(8000)
) AS r;
GO
-- nation: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/nation/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [n_nationkey] int '$.n_nationkey',
    [n_name]      varchar(8000) '$.n_name',
    [n_regionkey] int '$.n_regionkey',
    [n_comment]   varchar(8000) '$.n_comment'
) AS j;
GO
-- customer: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/customer/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- customer: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/customer/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- customer: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/customer/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [c_custkey]    bigint,
    [c_name]       varchar(8000),
    [c_address]    varchar(8000),
    [c_nationkey]  int,
    [c_phone]      varchar(8000),
    [c_acctbal]    numeric(15,2),
    [c_mktsegment] varchar(8000),
    [c_comment]    varchar(8000)
) AS r;
GO
-- customer: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/customer/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [c_custkey]    bigint '$.c_custkey',
    [c_name]       varchar(8000) '$.c_name',
    [c_address]    varchar(8000) '$.c_address',
    [c_nationkey]  int '$.c_nationkey',
    [c_phone]      varchar(8000) '$.c_phone',
    [c_acctbal]    numeric(15,2) '$.c_acctbal',
    [c_mktsegment] varchar(8000) '$.c_mktsegment',
    [c_comment]    varchar(8000) '$.c_comment'
) AS j;
GO
-- orders: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- orders: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/orders/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- orders: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/orders/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [o_orderkey]      bigint,
    [o_custkey]       bigint,
    [o_orderstatus]   varchar(8000),
    [o_totalprice]    numeric(15,2),
    [o_orderdate]     date,
    [o_orderpriority] varchar(8000),
    [o_clerk]         varchar(8000),
    [o_shippriority]  int,
    [o_comment]       varchar(8000)
) AS r;
GO
-- orders: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/orders/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [o_orderkey]      bigint '$.o_orderkey',
    [o_custkey]       bigint '$.o_custkey',
    [o_orderstatus]   varchar(8000) '$.o_orderstatus',
    [o_totalprice]    numeric(15,2) '$.o_totalprice',
    [o_orderdate]     date '$.o_orderdate',
    [o_orderpriority] varchar(8000) '$.o_orderpriority',
    [o_clerk]         varchar(8000) '$.o_clerk',
    [o_shippriority]  int '$.o_shippriority',
    [o_comment]       varchar(8000) '$.o_comment'
) AS j;
GO
-- lineitem: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/lineitem/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- lineitem: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/lineitem/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- lineitem: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/lineitem/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [l_orderkey]      bigint,
    [l_partkey]       bigint,
    [l_suppkey]       bigint,
    [l_linenumber]    bigint,
    [l_quantity]      numeric(15,2),
    [l_extendedprice] numeric(15,2),
    [l_discount]      numeric(15,2),
    [l_tax]           numeric(15,2),
    [l_returnflag]    varchar(8000),
    [l_linestatus]    varchar(8000),
    [l_shipdate]      date,
    [l_commitdate]    date,
    [l_receiptdate]   date,
    [l_shipinstruct]  varchar(8000),
    [l_shipmode]      varchar(8000),
    [l_comment]       varchar(8000)
) AS r;
GO
-- lineitem: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/lineitem/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [l_orderkey]      bigint '$.l_orderkey',
    [l_partkey]       bigint '$.l_partkey',
    [l_suppkey]       bigint '$.l_suppkey',
    [l_linenumber]    bigint '$.l_linenumber',
    [l_quantity]      numeric(15,2) '$.l_quantity',
    [l_extendedprice] numeric(15,2) '$.l_extendedprice',
    [l_discount]      numeric(15,2) '$.l_discount',
    [l_tax]           numeric(15,2) '$.l_tax',
    [l_returnflag]    varchar(8000) '$.l_returnflag',
    [l_linestatus]    varchar(8000) '$.l_linestatus',
    [l_shipdate]      date '$.l_shipdate',
    [l_commitdate]    date '$.l_commitdate',
    [l_receiptdate]   date '$.l_receiptdate',
    [l_shipinstruct]  varchar(8000) '$.l_shipinstruct',
    [l_shipmode]      varchar(8000) '$.l_shipmode',
    [l_comment]       varchar(8000) '$.l_comment'
) AS j;
GO
-- part: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/part/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- part: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/part/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- part: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/part/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [p_partkey]     bigint,
    [p_name]        varchar(8000),
    [p_mfgr]        varchar(8000),
    [p_brand]       varchar(8000),
    [p_type]        varchar(8000),
    [p_size]        int,
    [p_container]   varchar(8000),
    [p_retailprice] numeric(15,2),
    [p_comment]     varchar(8000)
) AS r;
GO
-- part: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/part/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [p_partkey]     bigint '$.p_partkey',
    [p_name]        varchar(8000) '$.p_name',
    [p_mfgr]        varchar(8000) '$.p_mfgr',
    [p_brand]       varchar(8000) '$.p_brand',
    [p_type]        varchar(8000) '$.p_type',
    [p_size]        int '$.p_size',
    [p_container]   varchar(8000) '$.p_container',
    [p_retailprice] numeric(15,2) '$.p_retailprice',
    [p_comment]     varchar(8000) '$.p_comment'
) AS j;
GO
-- supplier: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/supplier/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- supplier: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/supplier/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- supplier: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/supplier/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [s_suppkey]   bigint,
    [s_name]      varchar(8000),
    [s_address]   varchar(8000),
    [s_nationkey] int,
    [s_phone]     varchar(8000),
    [s_acctbal]   numeric(15,2),
    [s_comment]   varchar(8000)
) AS r;
GO
-- supplier: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/supplier/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [s_suppkey]   bigint '$.s_suppkey',
    [s_name]      varchar(8000) '$.s_name',
    [s_address]   varchar(8000) '$.s_address',
    [s_nationkey] int '$.s_nationkey',
    [s_phone]     varchar(8000) '$.s_phone',
    [s_acctbal]   numeric(15,2) '$.s_acctbal',
    [s_comment]   varchar(8000) '$.s_comment'
) AS j;
GO
-- partsupp: parquet
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/partsupp/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- partsupp: delta
-- BULK points at the Delta table folder.
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/delta/partsupp/',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'DELTA') AS r;
GO
-- partsupp: csv
SELECT TOP (100) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/csv/partsupp/*.csv',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIRSTROW        = 2,        -- skip the header row
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (
    [ps_partkey]    bigint,
    [ps_suppkey]    bigint,
    [ps_availqty]   bigint,
    [ps_supplycost] numeric(15,2),
    [ps_comment]    varchar(8000)
) AS r;
GO
-- partsupp: json
-- PolyBase has no FORMAT = 'JSON': read one document per line, then parse it.
SELECT TOP (100) j.*
FROM OPENROWSET(
    BULK 'tpch/sf0.1/json/partsupp/*.json',
    DATA_SOURCE     = 'ProjectDataset',
    FORMAT          = 'CSV',
    FIELDTERMINATOR = '0x0b',
    FIELDQUOTE      = '0x0b',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001'
) WITH (doc nvarchar(max)) AS r
CROSS APPLY OPENJSON(r.doc) WITH (
    [ps_partkey]    bigint '$.ps_partkey',
    [ps_suppkey]    bigint '$.ps_suppkey',
    [ps_availqty]   bigint '$.ps_availqty',
    [ps_supplycost] numeric(15,2) '$.ps_supplycost',
    [ps_comment]    varchar(8000) '$.ps_comment'
) AS j;
GO
-- Database views:
CREATE SCHEMA [tpch];
GO

CREATE OR ALTER VIEW [tpch].[region] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/region/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[nation] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/nation/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[customer] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/customer/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[orders] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/orders/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[lineitem] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/lineitem/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[part] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/part/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[supplier] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/supplier/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
CREATE OR ALTER VIEW [tpch].[partsupp] AS
SELECT * FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/partsupp/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
GO
-- Joins (same session as database views):
-- Stage the needed columns once, then join. Joining many PolyBase views directly
-- was very slow on SQL Server 2025 Express in our tests; staging took seconds.
SELECT l_orderkey, l_partkey, l_suppkey, l_extendedprice, l_discount INTO #lineitem FROM tpch.lineitem;
SELECT o_orderkey, o_custkey, o_orderdate INTO #orders FROM tpch.orders;
SELECT c_custkey, c_nationkey INTO #customer FROM tpch.customer;
SELECT n_nationkey, n_regionkey INTO #nation FROM tpch.nation;
SELECT r_regionkey, r_name INTO #region FROM tpch.region;
SELECT p_partkey INTO #part FROM tpch.part;
SELECT s_suppkey INTO #supplier FROM tpch.supplier;
SELECT ps_partkey, ps_suppkey INTO #partsupp FROM tpch.partsupp;

-- All 8 tables: expect 600,572 rows (one per line item).
SELECT COUNT_BIG(*) AS joined_lineitems
FROM #lineitem  AS l
JOIN #orders    AS o  ON o.o_orderkey   = l.l_orderkey
JOIN #customer  AS c  ON c.c_custkey    = o.o_custkey
JOIN #nation    AS n  ON n.n_nationkey  = c.c_nationkey
JOIN #region    AS rg ON rg.r_regionkey = n.n_regionkey
JOIN #part      AS p  ON p.p_partkey    = l.l_partkey
JOIN #supplier  AS s  ON s.s_suppkey    = l.l_suppkey
JOIN #partsupp  AS ps ON ps.ps_partkey  = l.l_partkey AND ps.ps_suppkey = l.l_suppkey;

-- Revenue by customer region and year
SELECT rg.r_name AS region, YEAR(o.o_orderdate) AS order_year,
       SUM(l.l_extendedprice * (1 - l.l_discount)) AS revenue
FROM #lineitem AS l
JOIN #orders   AS o  ON o.o_orderkey   = l.l_orderkey
JOIN #customer AS c  ON c.c_custkey    = o.o_custkey
JOIN #nation   AS n  ON n.n_nationkey  = c.c_nationkey
JOIN #region   AS rg ON rg.r_regionkey = n.n_regionkey
GROUP BY rg.r_name, YEAR(o.o_orderdate)
ORDER BY region, order_year;
GO
