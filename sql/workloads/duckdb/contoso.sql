-- Q01 | Merchandise margin by category and booked currency | joins: 1 | pattern: business report
SELECT p.CategoryName AS category, s.CurrencyCode AS currency,
       SUM(s.Quantity) AS units, SUM(s.Quantity * (s.NetPrice - s.UnitCost)) AS margin
FROM contoso.sales s JOIN contoso.product p ON p.ProductKey = s.ProductKey
GROUP BY p.CategoryName, s.CurrencyCode ORDER BY category, currency;

-- Q02 | Booked USD sales by store market, product category and customer continent | joins: 5 | pattern: multi-table join
SELECT st.CountryName AS market, p.CategoryName AS category, c.Continent AS customer_continent,
       COUNT(*) AS lines, SUM(CAST(s.Quantity * s.NetPrice AS DECIMAL(17,5)) * s.ExchangeRate) AS booked_usd
FROM contoso.sales s
JOIN contoso.orders o ON o.OrderKey = s.OrderKey
JOIN contoso.store st ON st.StoreKey = o.StoreKey
JOIN contoso.customer c ON c.CustomerKey = o.CustomerKey
JOIN contoso.product p ON p.ProductKey = s.ProductKey
JOIN contoso.date d ON d.Date = s.OrderDate
WHERE d.Year >= 2022
GROUP BY st.CountryName, p.CategoryName, c.Continent ORDER BY market, category, customer_continent;

-- Q03 | Top products by margin on US-dollar orders | joins: 1 | pattern: top-N
SELECT p.ProductKey, p.ProductName, SUM(s.Quantity * (s.NetPrice - s.UnitCost)) AS margin
FROM contoso.sales s JOIN contoso.product p ON p.ProductKey = s.ProductKey
WHERE s.CurrencyCode = 'USD'
GROUP BY p.ProductKey, p.ProductName ORDER BY margin DESC, p.ProductKey
LIMIT 15;

-- Q04 | Monthly order and delivery volume | joins: 0 | pattern: time series
SELECT YEAR(DT) * 100 + MONTH(DT) AS order_month, COUNT(*) AS orders,
       COUNT(DeliveryDate) AS delivered
FROM contoso.orders GROUP BY YEAR(DT), MONTH(DT) ORDER BY order_month;

-- Q05 | Running booked sales by category | joins: 1 | pattern: window
WITH monthly AS (
    SELECT p.CategoryName AS category, YEAR(s.OrderDate) * 100 + MONTH(s.OrderDate) AS month_key,
           SUM(CAST(s.Quantity * s.NetPrice AS DECIMAL(17,5)) * s.ExchangeRate) AS booked_usd
    FROM contoso.sales s JOIN contoso.product p ON p.ProductKey = s.ProductKey
    GROUP BY p.CategoryName, YEAR(s.OrderDate), MONTH(s.OrderDate)
)
SELECT category, month_key, booked_usd,
       SUM(booked_usd) OVER (PARTITION BY category ORDER BY month_key ROWS UNBOUNDED PRECEDING) AS running_usd
FROM monthly ORDER BY category, month_key;

-- Q06 | Recent orders for one customer | joins: 0 | pattern: selective lookup
SELECT OrderKey, CustomerKey, DT, DeliveryDate, CurrencyCode
FROM contoso.orders WHERE CustomerKey = (SELECT MIN(CustomerKey) FROM contoso.orders)
ORDER BY DT DESC, OrderKey DESC
LIMIT 20;

-- Q07 | Orders delivered more than five days after booking by market | joins: 1 | pattern: delivery SLA
SELECT st.CountryName AS market, COUNT(*) AS delivered,
       SUM(CASE WHEN date_diff('day', o.DT, o.DeliveryDate) > 5 THEN 1 ELSE 0 END) AS late
FROM contoso.orders o JOIN contoso.store st ON st.StoreKey = o.StoreKey
WHERE o.DeliveryDate IS NOT NULL GROUP BY st.CountryName ORDER BY market;

-- Q08 | Share of booked exchange rates matching the daily rate table | joins: 1 | pattern: reconciliation
SELECT s.CurrencyCode, COUNT(*) AS lines,
       SUM(CASE WHEN x.Exchange = s.ExchangeRate THEN 1 ELSE 0 END) AS same_rate,
       SUM(CASE WHEN x.Date IS NULL THEN 1 ELSE 0 END) AS missing_reference
FROM contoso.sales s LEFT JOIN contoso.currencyexchange x
  ON x.Date = s.OrderDate AND x.FromCurrency = s.CurrencyCode AND x.ToCurrency = 'USD'
GROUP BY s.CurrencyCode ORDER BY s.CurrencyCode;
