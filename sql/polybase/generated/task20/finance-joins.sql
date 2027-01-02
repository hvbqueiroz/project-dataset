-- Stage only the columns needed for this example.
SELECT account_id, security_id, trade_ts, quantity, price INTO #trade FROM finance.trade;
SELECT security_id, exchange_id INTO #security FROM finance.security;
SELECT exchange_id, code INTO #exchange FROM finance.exchange;
SELECT account_id INTO #account FROM finance.account;
SELECT security_id, trade_date INTO #daily_price FROM finance.daily_price;
-- Join check: expect 5,199,981 rows. Daily prices are optional on the trade date.
SELECT COUNT_BIG(*) AS joined_rows
FROM #trade t
JOIN #security s ON s.security_id = t.security_id
JOIN #exchange e ON e.exchange_id = s.exchange_id
JOIN #account a ON a.account_id = t.account_id
LEFT JOIN #daily_price p ON p.security_id = t.security_id
    AND p.trade_date = CAST(t.trade_ts AS date);
-- Traded notional by exchange and calendar month
SELECT e.code, YEAR(t.trade_ts) AS trade_year, MONTH(t.trade_ts) AS trade_month,
       SUM(t.quantity * t.price) AS traded_notional
FROM #trade t
JOIN #security s ON s.security_id = t.security_id
JOIN #exchange e ON e.exchange_id = s.exchange_id
GROUP BY e.code, YEAR(t.trade_ts), MONTH(t.trade_ts)
ORDER BY e.code, trade_year, trade_month;
