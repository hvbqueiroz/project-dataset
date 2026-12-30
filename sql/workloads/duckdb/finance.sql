-- Q01 | Net filled trade cash flow by account category and trade currency | joins: 2 | pattern: business report
SELECT a.account_type, s.currency, COUNT(*) AS fills,
       SUM(CASE WHEN t.side = 'SELL' THEN t.quantity * t.price ELSE -t.quantity * t.price END - t.fees) AS cash_flow
FROM finance.trade t JOIN finance.account a ON a.account_id = t.account_id
JOIN finance.security s ON s.security_id = t.security_id
WHERE t.status = 'FILLED'
GROUP BY a.account_type, s.currency ORDER BY a.account_type, s.currency;

-- Q02 | Execution price versus close by market, sector and client region | joins: 4 | pattern: multi-table join
SELECT e.code AS market, s.sector, a.region, COUNT(*) AS fills,
       SUM(t.quantity * (t.price - p."close")) AS signed_price_slippage
FROM finance.trade t JOIN finance.account a ON a.account_id = t.account_id
JOIN finance.security s ON s.security_id = t.security_id
JOIN finance.exchange e ON e.exchange_id = s.exchange_id
JOIN finance.daily_price p ON p.security_id = s.security_id AND p.trade_date = CAST(t.trade_ts AS DATE)
WHERE t.status = 'FILLED' AND t.trade_ts >= CAST('2026-12-21' AS DATE)
GROUP BY e.code, s.sector, a.region ORDER BY market, s.sector, a.region;

-- Q03 | Most active accounts in the last trading week | joins: 0 | pattern: top-N
SELECT account_id, COUNT(*) AS fills, SUM(CAST(quantity AS BIGINT)) AS shares
FROM finance.trade WHERE status = 'FILLED' AND trade_ts >= CAST('2026-12-25' AS DATE)
GROUP BY account_id ORDER BY fills DESC, account_id
LIMIT 15;

-- Q04 | Daily volume-weighted execution price for five securities | joins: 0 | pattern: time series
SELECT security_id, CAST(trade_ts AS DATE) AS trade_day, SUM(CAST(quantity AS BIGINT)) AS shares,
       CAST(CAST(SUM(quantity * price) AS DECIMAL(28,4)) /
            NULLIF(SUM(CAST(quantity AS BIGINT)), 0) AS DECIMAL(18,4)) AS vwap
FROM finance.trade WHERE status = 'FILLED' AND security_id <= 5 AND trade_ts >= CAST('2026-12-01' AS DATE)
GROUP BY security_id, CAST(trade_ts AS DATE) ORDER BY security_id, trade_day;

-- Q05 | December running trading volume by security | joins: 0 | pattern: window
SELECT security_id, trade_date, volume,
       SUM(volume) OVER (PARTITION BY security_id ORDER BY trade_date ROWS UNBOUNDED PRECEDING) AS running_volume
FROM finance.daily_price WHERE security_id <= 5 AND trade_date >= CAST('2026-12-01' AS DATE)
ORDER BY security_id, trade_date;

-- Q06 | Most recent orders for account 1 | joins: 0 | pattern: selective lookup
SELECT trade_id, security_id, trade_ts, side, quantity, price, fees, status
FROM finance.trade WHERE account_id = 1 ORDER BY trade_ts DESC, trade_id DESC
LIMIT 20;

-- Q07 | Largest quoted spreads by security and day | joins: 0 | pattern: liquidity
SELECT security_id, CAST(quote_ts AS DATE) AS quote_day, COUNT(*) AS quotes,
       MAX(ask - bid) AS max_spread, SUM(ask - bid) AS sum_spread
FROM finance.quote WHERE security_id <= 10 AND quote_ts >= CAST('2026-12-21' AS DATE)
GROUP BY security_id, CAST(quote_ts AS DATE) ORDER BY security_id, quote_day;

-- Q08 | Canceled and filled order counts by exchange and side | joins: 2 | pattern: order quality
SELECT e.code AS market, t.side, COUNT(*) AS orders,
       SUM(CASE WHEN t.status = 'CANCELED' THEN 1 ELSE 0 END) AS canceled
FROM finance.trade t JOIN finance.security s ON s.security_id = t.security_id
JOIN finance.exchange e ON e.exchange_id = s.exchange_id
GROUP BY e.code, t.side ORDER BY market, t.side;
