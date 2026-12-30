-- Q01 | Shipping volume and booked value by carrier mode | joins: 0 | pattern: business report
SELECT l_shipmode AS ship_mode, COUNT(*) AS line_count,
       SUM(l_quantity) AS units, SUM(l_extendedprice) AS booked_value
FROM tpch.lineitem
GROUP BY l_shipmode ORDER BY ship_mode;

-- Q02 | Late deliveries by supplier origin and receiving region | joins: 6 | pattern: multi-table join
SELECT rg.r_name AS receiving_region, sn.n_name AS supplier_country,
       COUNT(*) AS deliveries, SUM(CASE WHEN l.l_receiptdate > l.l_commitdate THEN 1 ELSE 0 END) AS late
FROM tpch.lineitem l
JOIN tpch.orders o ON o.o_orderkey = l.l_orderkey
JOIN tpch.customer c ON c.c_custkey = o.o_custkey
JOIN tpch.nation cn ON cn.n_nationkey = c.c_nationkey
JOIN tpch.region rg ON rg.r_regionkey = cn.n_regionkey
JOIN tpch.supplier s ON s.s_suppkey = l.l_suppkey
JOIN tpch.nation sn ON sn.n_nationkey = s.s_nationkey
WHERE o.o_orderdate >= CAST('1996-07-01' AS DATE) AND o.o_orderdate < CAST('1997-01-01' AS DATE)
GROUP BY rg.r_name, sn.n_name ORDER BY receiving_region, supplier_country;

-- Q03 | Suppliers with the most units delivered after the promised date | joins: 1 | pattern: top-N
SELECT TOP (12) s.s_suppkey, s.s_name, SUM(l.l_quantity) AS late_units
FROM tpch.lineitem l JOIN tpch.supplier s ON s.s_suppkey = l.l_suppkey
WHERE l.l_receiptdate > l.l_commitdate AND YEAR(l.l_receiptdate) = 1997
GROUP BY s.s_suppkey, s.s_name ORDER BY late_units DESC, s.s_suppkey;

-- Q04 | Monthly returned units by shipping mode | joins: 0 | pattern: time series
SELECT YEAR(l_shipdate) * 100 + MONTH(l_shipdate) AS ship_month, l_shipmode,
       SUM(l_quantity) AS units_shipped,
       SUM(CASE WHEN l_returnflag = 'R' THEN l_quantity ELSE 0 END) AS units_returned
FROM tpch.lineitem WHERE YEAR(l_shipdate) = 1995
GROUP BY YEAR(l_shipdate), MONTH(l_shipdate), l_shipmode ORDER BY ship_month, l_shipmode;

-- Q05 | Running booked order value by customer segment | joins: 1 | pattern: window
WITH monthly AS (
    SELECT c.c_mktsegment AS segment, YEAR(o.o_orderdate) * 100 + MONTH(o.o_orderdate) AS month_key,
           SUM(o.o_totalprice) AS booked
    FROM tpch.orders o JOIN tpch.customer c ON c.c_custkey = o.o_custkey
    GROUP BY c.c_mktsegment, YEAR(o.o_orderdate), MONTH(o.o_orderdate)
)
SELECT segment, month_key, booked,
       SUM(booked) OVER (PARTITION BY segment ORDER BY month_key ROWS UNBOUNDED PRECEDING) AS running_booked
FROM monthly ORDER BY segment, month_key;

-- Q06 | Order history for customer 1 | joins: 0 | pattern: selective lookup
SELECT o_orderkey, o_orderdate, o_orderstatus, o_totalprice
FROM tpch.orders WHERE o_custkey = 1 ORDER BY o_orderdate DESC, o_orderkey;

-- Q07 | Low-stock supplier combinations by part brand | joins: 1 | pattern: inventory
SELECT p.p_brand AS brand, COUNT(*) AS low_stock_pairs,
       SUM(ps.ps_availqty) AS available_units
FROM tpch.partsupp ps JOIN tpch.part p ON p.p_partkey = ps.ps_partkey
WHERE ps.ps_availqty < 100
GROUP BY p.p_brand ORDER BY brand;

-- Q08 | Orders split across more than one shipping mode by priority | joins: 1 | pattern: service analysis
WITH split_orders AS (
    SELECT l_orderkey FROM tpch.lineitem GROUP BY l_orderkey HAVING COUNT(DISTINCT l_shipmode) > 1
)
SELECT o.o_orderpriority AS priority, COUNT(*) AS split_orders, SUM(o.o_totalprice) AS booked
FROM split_orders x JOIN tpch.orders o ON o.o_orderkey = x.l_orderkey
GROUP BY o.o_orderpriority ORDER BY priority;
