-- Q01 | Invoice margin by customer category | joins: 3 | pattern: business report
SELECT g.CustomerCategoryName AS category, COUNT(*) AS lines,
       SUM(l.LineProfit) AS profit, SUM(l.ExtendedPrice) AS invoiced
FROM wwi.sales_invoicelines l JOIN wwi.sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN wwi.sales_customers c ON c.CustomerID = i.CustomerID
JOIN wwi.sales_customercategories g ON g.CustomerCategoryID = c.CustomerCategoryID
GROUP BY g.CustomerCategoryName ORDER BY category;

-- Q02 | Frozen and ambient sales by delivery country and territory | joins: 6 | pattern: multi-table join
SELECT k.CountryName, sp.SalesTerritory, s.IsChillerStock,
       SUM(l.Quantity) AS units, SUM(l.ExtendedPrice) AS invoiced
FROM wwi.sales_invoicelines l
JOIN wwi.sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN wwi.sales_customers c ON c.CustomerID = i.CustomerID
JOIN wwi.application_cities ci ON ci.CityID = c.DeliveryCityID
JOIN wwi.application_stateprovinces sp ON sp.StateProvinceID = ci.StateProvinceID
JOIN wwi.application_countries k ON k.CountryID = sp.CountryID
JOIN wwi.warehouse_stockitems s ON s.StockItemID = l.StockItemID
GROUP BY k.CountryName, sp.SalesTerritory, s.IsChillerStock ORDER BY k.CountryName, sp.SalesTerritory, s.IsChillerStock;

-- Q03 | Stock items with the largest inventory shortfall | joins: 1 | pattern: top-N
SELECT s.StockItemID, s.StockItemName, h.QuantityOnHand,
       h.TargetStockLevel - h.QuantityOnHand AS units_short
FROM wwi.warehouse_stockitemholdings h JOIN wwi.warehouse_stockitems s ON s.StockItemID = h.StockItemID
WHERE h.QuantityOnHand < h.TargetStockLevel ORDER BY units_short DESC, s.StockItemID
LIMIT 12;

-- Q04 | Daily invoicing and cold-chain volume | joins: 0 | pattern: time series
SELECT InvoiceDate, COUNT(*) AS invoices, SUM(TotalChillerItems) AS chilled_items
FROM wwi.sales_invoices GROUP BY InvoiceDate ORDER BY InvoiceDate;

-- Q05 | Running invoiced value across order months | joins: 1 | pattern: window
WITH monthly AS (
    SELECT YEAR(i.InvoiceDate) * 100 + MONTH(i.InvoiceDate) AS month_key, SUM(l.ExtendedPrice) AS invoiced
    FROM wwi.sales_invoices i JOIN wwi.sales_invoicelines l ON l.InvoiceID = i.InvoiceID
    GROUP BY YEAR(i.InvoiceDate), MONTH(i.InvoiceDate)
)
SELECT month_key, invoiced, SUM(invoiced) OVER (ORDER BY month_key ROWS UNBOUNDED PRECEDING) AS running_invoiced
FROM monthly ORDER BY month_key;

-- Q06 | Recent invoices for one customer | joins: 0 | pattern: selective lookup
SELECT InvoiceID, CustomerID, InvoiceDate, IsCreditNote, TotalDryItems, TotalChillerItems
FROM wwi.sales_invoices WHERE CustomerID = (SELECT MIN(CustomerID) FROM wwi.sales_invoices)
ORDER BY InvoiceDate DESC, InvoiceID DESC
LIMIT 20;

-- Q07 | Orders picked after their promised date by delivery month | joins: 0 | pattern: delivery SLA
SELECT YEAR(ExpectedDeliveryDate) * 100 + MONTH(ExpectedDeliveryDate) AS month_key, COUNT(*) AS orders,
       SUM(CASE WHEN CAST(PickingCompletedWhen AS DATE) > ExpectedDeliveryDate THEN 1 ELSE 0 END) AS picked_late,
       SUM(CASE WHEN PickingCompletedWhen IS NULL THEN 1 ELSE 0 END) AS unpicked
FROM wwi.sales_orders
GROUP BY YEAR(ExpectedDeliveryDate), MONTH(ExpectedDeliveryDate) ORDER BY month_key;

-- Q08 | Geographic boundary storage by continent | joins: 0 | pattern: wide values
SELECT Continent, COUNT(Border) AS with_boundary, MAX(octet_length(encode(Border))) AS max_boundary_bytes,
       SUM(CAST(octet_length(encode(Border)) AS BIGINT)) AS total_boundary_bytes
FROM wwi.application_countries GROUP BY Continent ORDER BY Continent;
