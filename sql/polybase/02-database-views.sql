/* =============================================================================
   Project Dataset - the datasets as a queryable "database" (Step 2)
   Runs unchanged on SQL Server 2025 and Azure SQL Database.
   Requires 01-format-coverage.sql to have run once (schema pd, data source
   pd_abs, table pd.expected_rows).

   Creates one view per table over the public Parquet files, letting PolyBase
   infer column types, then:
     1. reports the inferred SQL types (useful for the website's schema pages),
     2. checks row counts through the views, and
     3. runs joins across the related tables and compares them with the
        results the generator server got in DuckDB.
   Reads about 0.2 GB per full run.
   ============================================================================= */
SET NOCOUNT ON;
GO

-- ---- 1. One view per table: pd.<dataset>_<table> ---------------------------
DECLARE @ds varchar(20), @size varchar(10), @tbl sysname, @sql nvarchar(max);
DECLARE v CURSOR LOCAL FAST_FORWARD FOR
    SELECT dataset, size, table_name FROM pd.expected_rows;
OPEN v;
FETCH NEXT FROM v INTO @ds, @size, @tbl;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = CONCAT(
        N'CREATE OR ALTER VIEW pd.', QUOTENAME(CONCAT(@ds, '_', @tbl)), N' AS', CHAR(10),
        N'SELECT * FROM OPENROWSET(', CHAR(10),
        N'    BULK ''', @ds, '/', @size, '/parquet/', @tbl, '/*.parquet'',', CHAR(10),
        N'    DATA_SOURCE = ''pd_abs'',', CHAR(10),
        N'    FORMAT = ''PARQUET'') AS r;');
    EXEC (@sql);
    FETCH NEXT FROM v INTO @ds, @size, @tbl;
END
CLOSE v; DEALLOCATE v;
GO

-- ---- 2. Inferred column types ------------------------------------------------
SELECT e.dataset, e.table_name, d.column_ordinal, d.name AS column_name,
       d.system_type_name AS sql_type, d.is_nullable, d.error_message
FROM pd.expected_rows AS e
CROSS APPLY sys.dm_exec_describe_first_result_set(
    N'SELECT * FROM pd.' + QUOTENAME(e.dataset + '_' + e.table_name), NULL, 0) AS d
ORDER BY e.dataset, e.table_name, d.column_ordinal;
GO

-- ---- 3. Row counts through the views -----------------------------------------
DECLARE @r TABLE (dataset varchar(20), table_name sysname, expected bigint, rows_read bigint);
DECLARE @ds varchar(20), @tbl sysname, @exp bigint, @n bigint, @sql nvarchar(max);
DECLARE c CURSOR LOCAL FAST_FORWARD FOR SELECT dataset, table_name, expected FROM pd.expected_rows;
OPEN c;
FETCH NEXT FROM c INTO @ds, @tbl, @exp;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sql = N'SELECT @n = COUNT_BIG(*) FROM pd.' + QUOTENAME(@ds + '_' + @tbl) + N';';
    EXEC sp_executesql @sql, N'@n bigint OUTPUT', @n = @n OUTPUT;
    INSERT @r VALUES (@ds, @tbl, @exp, @n);
    FETCH NEXT FROM c INTO @ds, @tbl, @exp;
END
CLOSE c; DEALLOCATE c;
SELECT *, status = CASE WHEN rows_read = expected THEN 'PASS' ELSE 'FAIL' END
FROM @r ORDER BY dataset, table_name;
GO

-- ---- 4. TPC-H: all 8 tables joined --------------------------------------------
-- Expected: 600,572 = one row per lineitem (every key has a match in TPC-H).
-- Stage each projection once to avoid slow direct multi-view PolyBase plans.
SELECT l_orderkey, l_partkey, l_suppkey, l_extendedprice, l_discount
INTO #tpch_lineitem FROM pd.tpch_lineitem;
SELECT o_orderkey, o_custkey, o_orderdate INTO #tpch_orders FROM pd.tpch_orders;
SELECT c_custkey, c_nationkey INTO #tpch_customer FROM pd.tpch_customer;
SELECT n_nationkey, n_regionkey INTO #tpch_nation FROM pd.tpch_nation;
SELECT r_regionkey, r_name INTO #tpch_region FROM pd.tpch_region;
SELECT p_partkey INTO #tpch_part FROM pd.tpch_part;
SELECT s_suppkey INTO #tpch_supplier FROM pd.tpch_supplier;
SELECT ps_partkey, ps_suppkey INTO #tpch_partsupp FROM pd.tpch_partsupp;

SELECT tpch_fully_joined_lineitems = COUNT_BIG(*),
       expected = 600572
FROM #tpch_lineitem    AS l
JOIN #tpch_orders      AS o  ON o.o_orderkey   = l.l_orderkey
JOIN #tpch_customer    AS c  ON c.c_custkey    = o.o_custkey
JOIN #tpch_nation      AS n  ON n.n_nationkey  = c.c_nationkey
JOIN #tpch_region      AS rg ON rg.r_regionkey = n.n_regionkey
JOIN #tpch_part        AS p  ON p.p_partkey    = l.l_partkey
JOIN #tpch_supplier    AS s  ON s.s_suppkey    = l.l_suppkey
JOIN #tpch_partsupp    AS ps ON ps.ps_partkey  = l.l_partkey
                            AND ps.ps_suppkey  = l.l_suppkey;

-- Demo query: revenue by customer region and year
SELECT region = rg.r_name,
       order_year = YEAR(o.o_orderdate),
       revenue = SUM(l.l_extendedprice * (1 - l.l_discount))
FROM #tpch_lineitem AS l
JOIN #tpch_orders   AS o  ON o.o_orderkey   = l.l_orderkey
JOIN #tpch_customer AS c  ON c.c_custkey    = o.o_custkey
JOIN #tpch_nation   AS n  ON n.n_nationkey  = c.c_nationkey
JOIN #tpch_region   AS rg ON rg.r_regionkey = n.n_regionkey
GROUP BY rg.r_name, YEAR(o.o_orderdate)
ORDER BY region, order_year;

DROP TABLE #tpch_lineitem, #tpch_orders, #tpch_customer, #tpch_nation,
           #tpch_region, #tpch_part, #tpch_supplier, #tpch_partsupp;
GO

-- ---- 5. Contoso: all 8 tables joined -------------------------------------------
-- Same join the generator server ran in DuckDB (RESULTS.md, Contoso 1M):
-- expected 2,349,091 matched sales lines, 1,192,822 of them with equal rates.
-- Stage each projection once to avoid the slow direct eight-view PolyBase plan.
SELECT OrderKey, LineNumber, OrderDate, CustomerKey, StoreKey, ProductKey,
       CurrencyCode, ExchangeRate, Quantity, NetPrice
INTO #contoso_sales FROM pd.contoso_sales;
SELECT OrderKey, CustomerKey, StoreKey INTO #contoso_orders FROM pd.contoso_orders;
SELECT OrderKey, RowNumber, ProductKey INTO #contoso_orderrows FROM pd.contoso_orderrows;
SELECT CustomerKey INTO #contoso_customer FROM pd.contoso_customer;
SELECT ProductKey INTO #contoso_product FROM pd.contoso_product;
SELECT StoreKey, CountryName INTO #contoso_store FROM pd.contoso_store;
SELECT [Date], [Year] INTO #contoso_date FROM pd.contoso_date;
SELECT [Date], FromCurrency, ToCurrency, Exchange
INTO #contoso_currencyexchange FROM pd.contoso_currencyexchange;

SELECT contoso_matched_sales_lines = COUNT_BIG(*),
       equal_rates = SUM(CASE WHEN x.Exchange = s.ExchangeRate THEN 1 ELSE 0 END),
       expected_lines = 2349091,
       expected_equal_rates = 1192822
FROM #contoso_sales              AS s
JOIN #contoso_orders             AS o  ON o.OrderKey = s.OrderKey
                                      AND o.CustomerKey = s.CustomerKey
                                      AND o.StoreKey = s.StoreKey
JOIN #contoso_orderrows          AS r  ON r.OrderKey = o.OrderKey
                                      AND r.RowNumber = s.LineNumber
                                      AND r.ProductKey = s.ProductKey
JOIN #contoso_customer           AS c  ON c.CustomerKey = o.CustomerKey
JOIN #contoso_product            AS p  ON p.ProductKey = r.ProductKey
JOIN #contoso_store              AS st ON st.StoreKey = o.StoreKey
JOIN #contoso_date               AS d  ON d.[Date] = s.OrderDate
JOIN #contoso_currencyexchange   AS x  ON x.[Date] = d.[Date]
                                      AND x.FromCurrency = s.CurrencyCode
                                      AND x.ToCurrency = 'USD';

-- Demo query: net sales in USD by store country and year
SELECT store_country = st.CountryName,
       order_year = d.[Year],
       net_sales_usd = SUM(s.Quantity * s.NetPrice * s.ExchangeRate)
FROM #contoso_sales AS s
JOIN #contoso_store AS st ON st.StoreKey = s.StoreKey
JOIN #contoso_date  AS d  ON d.[Date] = s.OrderDate
GROUP BY st.CountryName, d.[Year]
ORDER BY store_country, order_year;

DROP TABLE #contoso_sales, #contoso_orders, #contoso_orderrows, #contoso_customer,
           #contoso_product, #contoso_store, #contoso_date, #contoso_currencyexchange;
GO
