-- Stage only the columns needed for this example.
SELECT InvoiceID, StockItemID, PackageTypeID, ExtendedPrice INTO #sales_invoicelines FROM wwi.sales_invoicelines;
SELECT InvoiceID, CustomerID, OrderID, SalespersonPersonID, DeliveryMethodID, InvoiceDate INTO #sales_invoices FROM wwi.sales_invoices;
SELECT CustomerID, CustomerCategoryID INTO #sales_customers FROM wwi.sales_customers;
SELECT OrderID INTO #sales_orders FROM wwi.sales_orders;
SELECT PersonID INTO #application_people FROM wwi.application_people;
SELECT DeliveryMethodID INTO #application_deliverymethods FROM wwi.application_deliverymethods;
SELECT StockItemID INTO #warehouse_stockitems FROM wwi.warehouse_stockitems;
SELECT PackageTypeID INTO #warehouse_packagetypes FROM wwi.warehouse_packagetypes;
-- Join check: expect 228,265 rows. Orders are optional on invoices.
SELECT COUNT_BIG(*) AS joined_rows
FROM #sales_invoicelines l
JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN #sales_customers c ON c.CustomerID = i.CustomerID
LEFT JOIN #sales_orders o ON o.OrderID = i.OrderID
JOIN #application_people p ON p.PersonID = i.SalespersonPersonID
JOIN #application_deliverymethods d ON d.DeliveryMethodID = i.DeliveryMethodID
JOIN #warehouse_stockitems s ON s.StockItemID = l.StockItemID
JOIN #warehouse_packagetypes k ON k.PackageTypeID = l.PackageTypeID;
-- Invoiced amount by customer category ID and year
SELECT c.CustomerCategoryID, YEAR(i.InvoiceDate) AS invoice_year,
       SUM(l.ExtendedPrice) AS invoiced_amount
FROM #sales_invoicelines l
JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN #sales_customers c ON c.CustomerID = i.CustomerID
GROUP BY c.CustomerCategoryID, YEAR(i.InvoiceDate)
ORDER BY c.CustomerCategoryID, invoice_year;
