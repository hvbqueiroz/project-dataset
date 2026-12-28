"""Generate synthetic finance and trading data in the five Project Dataset formats."""

from __future__ import annotations

from datetime import date, timedelta

from synthetic_common import generate, parser, positive_int, relationship

END_DATE = date(2026, 12, 31)
KEYS = {
    "exchange": ["exchange_id"],
    "security": ["security_id"],
    "account": ["account_id"],
    "daily_price": ["security_id", "trade_date"],
    "quote": ["security_id", "quote_ts"],
    "trade": ["trade_id"],
}
RELATIONSHIPS = [
    relationship("security_exchange", "security", ["exchange_id"], "exchange", ["exchange_id"]),
    relationship("daily_price_security", "daily_price", ["security_id"], "security", ["security_id"]),
    relationship("quote_security", "quote", ["security_id"], "security", ["security_id"]),
    relationship("trade_security", "trade", ["security_id"], "security", ["security_id"]),
    relationship("trade_account", "trade", ["account_id"], "account", ["account_id"]),
]
RULES = {
    "duplicate tickers": "SELECT count(*) - count(DISTINCT ticker) FROM security",
    "security currency does not match exchange": """
        SELECT count(*) FROM security JOIN exchange USING (exchange_id)
        WHERE security.currency IS DISTINCT FROM exchange.currency
    """,
    "weekend daily prices": "SELECT count(*) FROM daily_price WHERE isodow(trade_date) > 5",
    "weekend quotes": "SELECT count(*) FROM quote WHERE isodow(quote_ts) > 5",
    "weekend trades": "SELECT count(*) FROM trade WHERE isodow(trade_ts) > 5",
    "invalid daily price bounds": """
        SELECT count(*) FROM daily_price
        WHERE low <= 0 OR high < greatest(open, close) OR low > least(open, close) OR adj_close <= 0
    """,
    "crossed or locked quotes": "SELECT count(*) FROM quote WHERE bid >= ask",
    "quotes outside daily price bounds": """
        SELECT count(*) FROM quote q LEFT JOIN daily_price p
          ON q.security_id = p.security_id AND q.quote_ts::DATE = p.trade_date
        WHERE p.security_id IS NULL OR NOT (q.bid BETWEEN p.low AND p.high AND q.ask BETWEEN p.low AND p.high)
    """,
    "trades outside daily price bounds": """
        SELECT count(*) FROM trade t LEFT JOIN daily_price p
          ON t.security_id = p.security_id AND t.trade_ts::DATE = p.trade_date
        WHERE p.security_id IS NULL OR NOT (t.price BETWEEN p.low AND p.high)
    """,
    "quotes outside exchange hours": """
        SELECT count(*) FROM quote JOIN security USING (security_id) JOIN exchange USING (exchange_id)
        WHERE quote_ts::TIME < open_time::TIME OR quote_ts::TIME >= close_time::TIME
    """,
    "trades outside exchange hours": """
        SELECT count(*) FROM trade JOIN security USING (security_id) JOIN exchange USING (exchange_id)
        WHERE trade_ts::TIME < open_time::TIME OR trade_ts::TIME >= close_time::TIME
    """,
}


def build(con, args):
    start = END_DATE - timedelta(days=args.days - 1)
    con.execute("""
        CREATE TABLE exchange AS
        SELECT * FROM (VALUES
            (1, 'XNYS', 'New York Stock Exchange', 'US', 'USD', 'America/New_York', '09:30', '16:00'),
            (2, 'XNAS', 'Nasdaq', 'US', 'USD', 'America/New_York', '09:30', '16:00'),
            (3, 'XTSE', 'Toronto Stock Exchange', 'CA', 'CAD', 'America/Toronto', '09:30', '16:00'),
            (4, 'XLON', 'London Stock Exchange', 'GB', 'GBP', 'Europe/London', '08:00', '16:30'),
            (5, 'XPAR', 'Euronext Paris', 'FR', 'EUR', 'Europe/Paris', '09:00', '17:30'),
            (6, 'XETR', 'Xetra', 'DE', 'EUR', 'Europe/Berlin', '09:00', '17:30'),
            (7, 'XTKS', 'Tokyo Stock Exchange', 'JP', 'JPY', 'Asia/Tokyo', '09:00', '15:30'),
            (8, 'XASX', 'Australian Securities Exchange', 'AU', 'AUD', 'Australia/Sydney', '10:00', '16:00')
        ) v(exchange_id, code, name, country, currency, timezone, open_time, close_time);
        CREATE TEMP TABLE sector_profile AS
        SELECT * FROM (VALUES
            (0, 'Energy', 'Oil and gas', 0.021), (1, 'Materials', 'Specialty chemicals', 0.015),
            (2, 'Industrials', 'Industrial machinery', 0.014), (3, 'Consumer Discretionary', 'Specialty retail', 0.019),
            (4, 'Consumer Staples', 'Food products', 0.010), (5, 'Health Care', 'Medical equipment', 0.014),
            (6, 'Financials', 'Insurance', 0.015), (7, 'Information Technology', 'Software', 0.023),
            (8, 'Communication Services', 'Media', 0.017), (9, 'Utilities', 'Electric utilities', 0.009),
            (10, 'Real Estate', 'Commercial REITs', 0.013)
        ) v(sector_id, sector, industry, volatility);
    """)
    con.execute("""
        CREATE TABLE security AS
        SELECT i::INTEGER AS security_id, printf('PD%06d', i) AS ticker,
               printf('Project Markets %06d', i) AS name, e.exchange_id,
               s.sector, s.industry, e.currency,
               ?::DATE - (1 + floor(random() * 3650)::INTEGER) AS listing_date, true AS is_active
        FROM range(1, ?) r(i)
        JOIN exchange e ON (i - 1) % 8 + 1 = e.exchange_id
        JOIN sector_profile s ON (i - 1) % 11 = s.sector_id
        ORDER BY security_id
    """, [start, args.securities + 1])
    con.execute("""
        CREATE TABLE account AS
        SELECT i::INTEGER AS account_id,
               (['individual', 'joint', 'IRA', 'institutional'])[1 + (i - 1) % 4] AS account_type,
               (['North America', 'Europe', 'Asia Pacific'])[1 + (i - 1) % 3] AS region,
               ?::DATE - (1 + floor(random() * 2920)::INTEGER) AS opened_date,
               (['conservative', 'balanced', 'aggressive'])[1 + (i - 1) % 3] AS risk_profile,
               (['USD', 'CAD', 'GBP', 'EUR', 'JPY', 'AUD'])[1 + (i - 1) % 6] AS base_currency
        FROM range(1, ?) r(i)
    """, [start, args.accounts + 1])
    con.execute("""
        CREATE TEMP TABLE trading_day AS
        SELECT day::DATE AS trade_date, row_number() OVER (ORDER BY day) - 1 AS day_id
        FROM generate_series(?::DATE, ?::DATE, INTERVAL 1 DAY) t(day)
        WHERE isodow(day) <= 5
    """, [start, END_DATE])
    con.execute("""
        CREATE TEMP TABLE market_day AS
        WITH prices AS MATERIALIZED (
            SELECT s.security_id, 200000 + random() * 1800000 AS start_ticks, volatility,
                   e.open_time::TIME AS opens, e.close_time::TIME AS closes
            FROM security s JOIN sector_profile p USING (sector) JOIN exchange e USING (exchange_id)
        ), moves AS MATERIALIZED (
            SELECT security_id, trade_date, day_id, opens, closes, start_ticks,
                   volatility * sqrt(-2 * ln(1 - random())) * cos(2 * pi() * random())
                       - volatility * volatility / 2
                       + CASE WHEN random() < 0.02 THEN (2 * random() - 1) * 0.20 ELSE 0 END AS log_return
            FROM prices CROSS JOIN trading_day
        ), closes AS (
            SELECT *, greatest(10, least(10000000000,
                round(start_ticks * exp(sum(log_return) OVER (
                    PARTITION BY security_id ORDER BY trade_date ROWS UNBOUNDED PRECEDING
                )))))::BIGINT AS close_ticks
            FROM moves
        ), sessions AS (
            SELECT *, lag(close_ticks, 1, start_ticks::BIGINT) OVER (
                PARTITION BY security_id ORDER BY trade_date
            ) AS open_ticks
            FROM closes
        )
        SELECT security_id, trade_date, day_id, open_ticks, close_ticks,
               greatest(1, least(open_ticks, close_ticks) -
                   greatest(2, round(open_ticks * (0.001 + 0.015 * random()))::BIGINT)) AS low_ticks,
               greatest(open_ticks, close_ticks) +
                   greatest(2, round(open_ticks * (0.001 + 0.015 * random()))::BIGINT) AS high_ticks,
               trade_date + opens AS open_ts,
               date_diff('microsecond', trade_date + opens, trade_date + closes) AS session_us,
               (100 + floor(pow(random(), 3) * 2000000))::BIGINT AS volume
        FROM sessions ORDER BY security_id, trade_date;

        CREATE TABLE daily_price AS
        SELECT security_id, trade_date, (open_ticks * 0.0001)::DECIMAL(18,4) AS open,
               (high_ticks * 0.0001)::DECIMAL(18,4) AS high, (low_ticks * 0.0001)::DECIMAL(18,4) AS low,
               (close_ticks * 0.0001)::DECIMAL(18,4) AS close,
               (close_ticks * 0.0001)::DECIMAL(18,4) AS adj_close, volume
        FROM market_day;
    """)
    con.execute("""
        CREATE TABLE quote AS
        WITH samples AS MATERIALIZED (
            SELECT security_id, make_timestamp(epoch_us(open_ts) +
                       (((slot + 1) * (session_us - 1)::HUGEINT) // (?::BIGINT + 1))::BIGINT) AS quote_ts,
                   low_ticks + floor(random() * (high_ticks - low_ticks))::BIGINT AS bid_ticks,
                   high_ticks, greatest(1, round(open_ticks * (0.0001 + 0.0005 * random()))::BIGINT) AS spread,
                   (100 * (1 + floor(40 * random())))::INTEGER AS bid_size,
                   (100 * (1 + floor(40 * random())))::INTEGER AS ask_size
            FROM market_day CROSS JOIN range(?) q(slot)
        )
        SELECT security_id, quote_ts, (bid_ticks * 0.0001)::DECIMAL(18,4) AS bid,
               (least(high_ticks, bid_ticks + spread) * 0.0001)::DECIMAL(18,4) AS ask,
               bid_size, ask_size
        FROM samples ORDER BY security_id, quote_ts
    """, [args.quotes_per_security_day, args.quotes_per_security_day])
    con.execute("""
        CREATE TABLE trade AS
        WITH orders AS MATERIALIZED (
            SELECT (d.day_id * ? + i + 1)::BIGINT AS trade_id, d.day_id,
                   (1 + floor(pow(random(), 3) * ?))::INTEGER AS account_id,
                   (1 + floor(random() * ?))::INTEGER AS security_id,
                   CASE WHEN random() < 0.51 THEN 'BUY' ELSE 'SELL' END AS side,
                   (1 + floor(2000 * pow(random(), 2)))::INTEGER AS quantity,
                   CASE WHEN random() < 0.025 THEN 'CANCELED' ELSE 'FILLED' END AS status
            FROM trading_day d CROSS JOIN range(?) r(i)
        ), priced AS MATERIALIZED (
            SELECT trade_id, account_id, security_id,
                   make_timestamp(epoch_us(open_ts) + floor(random() * session_us)::BIGINT) AS trade_ts,
                   side, quantity,
                   ((low_ticks + floor(random() * (high_ticks - low_ticks + 1))::BIGINT)
                       * 0.0001)::DECIMAL(18,4) AS price, status
            FROM orders JOIN market_day USING (day_id, security_id)
        )
        SELECT trade_id, account_id, security_id, trade_ts, side, quantity, price,
               CASE WHEN status = 'CANCELED' THEN 0
                    ELSE greatest(0.25, 0.00045 * quantity * price) END::DECIMAL(18,4) AS fees, status
        FROM priced ORDER BY trade_id
    """, [args.trades_per_day, args.accounts, args.securities, args.trades_per_day])
    days = con.execute("SELECT count(*) FROM trading_day").fetchone()[0]
    quote_count, trade_count = con.execute(
        "SELECT (SELECT count(*) FROM quote), (SELECT count(*) FROM trade)"
    ).fetchone()
    if (quote_count, trade_count) != (
        days * args.securities * args.quotes_per_security_day, days * args.trades_per_day,
    ):
        raise ValueError("Quote or trade volume did not match the trading-day knobs")
    code, currency, orders, filled = con.execute("""
        SELECT code, e.currency, count(*), count(*) FILTER (WHERE status = 'FILLED')
        FROM trade JOIN security USING (security_id) JOIN exchange e USING (exchange_id)
        GROUP BY code, e.currency ORDER BY count(*) DESC, code LIMIT 1
    """).fetchone()
    return {
        "calendar_start": start.isoformat(), "calendar_end": END_DATE.isoformat(), "trading_days": days,
        "example_join": {
            "description": "Trade joined to security and exchange; busiest exchange by order count",
            "exchange": code, "currency": currency, "orders": orders, "filled": filled,
        },
    }


def main():
    ap = parser(__doc__)
    ap.add_argument("--securities", type=positive_int, default=500)
    ap.add_argument("--accounts", type=positive_int, default=20000)
    ap.add_argument("--days", type=positive_int, default=730)
    ap.add_argument("--trades-per-day", type=positive_int, default=10000)
    ap.add_argument("--quotes-per-security-day", type=positive_int, default=25)
    args = ap.parse_args()
    if args.days > END_DATE.toordinal():
        ap.error("calendar starts before year 1")
    generate(args, dataset="finance", title="Finance and trading (synthetic)", build=build,
             keys=KEYS, relationships=RELATIONSHIPS, rules=RULES)


if __name__ == "__main__":
    main()
