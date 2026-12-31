"""Generate synthetic finance and trading data in the five Project Dataset formats.

Accounts: individual/IRA/joint/institutional 62/20/13/5%; NA/EU/AP 55/28/17%;
USD/EUR/JPY within their regions 82/71/72%; the balance is CAD/GBP/AUD.
Risk conservative/balanced/aggressive is 32/48/20%, or 18/72/10% institutional.
10% open during the window. Trade activity is skewed toward longstanding accounts.
Exchange listing weights (NYSE/Nasdaq/TSX/LSE/Paris/Xetra/Tokyo/ASX):
19/25/7/7/4/5/22/11%; sector weights and base volatilities are in sector_profile.
USD-equivalent norms are 20-200, with JPY multiplied by 100. Security beta is
0.75-1.35; regional daily factor sigma 1.25%, sector sigma 0.6%; stock sigma
is 62% of sector volatility with 0.35 lognormal dispersion. Average daily
volume is lognormal (median 125,000 shares, sigma 1.35), with 0.3 daily noise.
Quotes interpolate open-to-close with two detrended sine components; spread
starts at 1-6 bps, bounded by the daily range. Order time follows a U-shaped
arcsine distribution. Liquidity weighted 97%, equal weight 3% to keep the tail.
Home-region preference is 59% plus incidental home trades on the global book
(about 70% total). 51% buys; 2.5% cancels. Sizes use a square skew up to 2,000,
or 20,000 institutional. Fee 4.5 bps, minimum 0.25, waived for cancellations.
Daily order totals scale as 0.6 + 0.4 * mean absolute regional shock in sigma
units, normalized to the requested average. No holiday or weekend sessions.
"""

from __future__ import annotations

from datetime import date, timedelta

import holidays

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
    "region risk or currency concentrated in one cell": """
        SELECT count(*) FROM (
            SELECT region FROM account GROUP BY region HAVING count(DISTINCT risk_profile) < 2
            UNION ALL
            SELECT region FROM account GROUP BY region HAVING count(DISTINCT base_currency) < 2
        )
    """,
    "account currency inconsistent with region": """
        SELECT count(*) FROM account WHERE NOT CASE region
          WHEN 'North America' THEN base_currency IN ('USD','CAD')
          WHEN 'Europe' THEN base_currency IN ('EUR','GBP')
          ELSE base_currency IN ('JPY','AUD') END
    """,
    "trades before account opening": """
        SELECT count(*) FROM trade JOIN account USING (account_id) WHERE trade_ts::DATE < opened_date
    """,
    "price, quote or trade on exchange holiday": """
        SELECT
          (SELECT count(*) FROM daily_price p JOIN security s USING (security_id)
           JOIN holiday h ON h.exchange_id=s.exchange_id AND h.day=p.trade_date)
          + (SELECT count(*) FROM quote p JOIN security s USING (security_id)
             JOIN holiday h ON h.exchange_id=s.exchange_id AND h.day=p.quote_ts::DATE)
          + (SELECT count(*) FROM trade p JOIN security s USING (security_id)
             JOIN holiday h ON h.exchange_id=s.exchange_id AND h.day=p.trade_ts::DATE)
    """,
    "trades outside prevailing quote": "SELECT sum(violations) FROM trade_validation",
}


def build(con, args):
    if args.size == "large":
        con.execute("SET threads = 4")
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
        SELECT *, sum(weight) OVER (ORDER BY sector_id) AS upper_weight FROM (VALUES
            (0, 'Energy', 'Oil and gas', 0.021, 7), (1, 'Materials', 'Specialty chemicals', 0.015, 6),
            (2, 'Industrials', 'Industrial machinery', 0.014, 13),
            (3, 'Consumer Discretionary', 'Specialty retail', 0.019, 11),
            (4, 'Consumer Staples', 'Food products', 0.010, 6),
            (5, 'Health Care', 'Medical equipment', 0.014, 12),
            (6, 'Financials', 'Insurance', 0.015, 16), (7, 'Information Technology', 'Software', 0.023, 19),
            (8, 'Communication Services', 'Media', 0.017, 4), (9, 'Utilities', 'Electric utilities', 0.009, 3),
            (10, 'Real Estate', 'Commercial REITs', 0.013, 3)
        ) v(sector_id, sector, industry, volatility, weight);
        CREATE TEMP TABLE exchange_profile AS
        SELECT *, sum(weight) OVER (ORDER BY exchange_id) AS upper_weight FROM (VALUES
          (1, 1, 19, 'Inc'), (2, 1, 25, 'Inc'), (3, 1, 7, 'Ltd'), (4, 2, 7, 'plc'),
          (5, 2, 4, 'SA'), (6, 2, 5, 'AG'), (7, 3, 22, 'KK'), (8, 3, 11, 'Ltd')
        ) v(exchange_id, market, weight, suffix);
    """)
    con.execute("""
        CREATE TABLE security AS
        WITH words AS (
          SELECT i, ['Cedar','Alder','Silver','Ivory','Maple','Ember','Coral','Copper',
                     'Amber','Willow','Laurel','Indigo','Juniper','Olive','Magnolia','Granite'][1 + ((i-1) % 16)] AS prefix,
                 ['Harbor','Stream','Bridge','Grove','Hill','Peak','Vale','Falls',
                  'Shore','Crest','Meadow','Ridge','Field','Heights','Lake','Forest'][1 + (((i-1) // 16) % 16)] AS stem,
                 ['Works','Ventures','Group','Industries','Holdings','Enterprises',
                  'Partners','Systems','Trading','Capital','Resources','Technologies'][1 + (((i-1) // 256) % 12)] AS company
          FROM range(1, ?) r(i)
        )
        SELECT i::INTEGER AS security_id, upper(left(prefix,2) || left(stem,2)) || i::VARCHAR AS ticker,
               prefix || stem || ' ' || company || ' ' || x.suffix AS name, e.exchange_id,
               s.sector, s.industry, e.currency,
               ?::DATE - (1 + floor(uniform_at(i,0,'listing') * 3650)::INTEGER) AS listing_date, true AS is_active
        FROM words
        JOIN exchange_profile x ON uniform_at(i,0,'exchange') * 100 >= x.upper_weight-x.weight
                                AND uniform_at(i,0,'exchange') * 100 < x.upper_weight
        JOIN exchange e USING (exchange_id)
        JOIN sector_profile s ON uniform_at(i,0,'sector') * 100 >= s.upper_weight-s.weight
                              AND uniform_at(i,0,'sector') * 100 < s.upper_weight
        ORDER BY security_id
    """, [args.securities + 1, start])
    con.execute("""
        CREATE TABLE account AS
        WITH attrs AS (
            SELECT i, uniform_at(i,0,'account-type') AS a, uniform_at(i,0,'region') AS r,
                   uniform_at(i,0,'risk') AS k, uniform_at(i,0,'currency') AS c,
                   uniform_at(i,0,'opened-age') AS age, uniform_at(i,0,'opened-window') < 0.10 AS recent
            FROM range(1, ?) t(i)
        )
        SELECT i::INTEGER AS account_id,
               CASE WHEN a<0.62 THEN 'individual' WHEN a<0.82 THEN 'IRA'
                    WHEN a<0.95 THEN 'joint' ELSE 'institutional' END AS account_type,
               CASE WHEN r<0.55 THEN 'North America' WHEN r<0.83 THEN 'Europe' ELSE 'Asia Pacific' END AS region,
               ?::DATE + CASE WHEN recent THEN floor(age * ?)::INTEGER
                              ELSE -1 - floor(age * 2920)::INTEGER END AS opened_date,
               CASE WHEN k < (CASE WHEN a<0.95 THEN 0.32 ELSE 0.18 END) THEN 'conservative'
                    WHEN k < (CASE WHEN a<0.95 THEN 0.80 ELSE 0.90 END) THEN 'balanced'
                    ELSE 'aggressive' END AS risk_profile,
               CASE WHEN r<0.55 THEN CASE WHEN c<0.82 THEN 'USD' ELSE 'CAD' END
                    WHEN r<0.83 THEN CASE WHEN c<0.71 THEN 'EUR' ELSE 'GBP' END
                    ELSE CASE WHEN c<0.72 THEN 'JPY' ELSE 'AUD' END END AS base_currency
        FROM attrs ORDER BY account_id
    """, [args.accounts + 1, start, args.days])
    con.execute("CREATE TEMP TABLE holiday(exchange_id INTEGER, day DATE)")
    days_in_years = range(start.year, END_DATE.year + 1)
    closures = []
    for exchange, country in con.execute("SELECT exchange_id, country FROM exchange").fetchall():
        # Nasdaq uses the same US equity-market closure calendar.
        dates = (holidays.financial_holidays("NYSE", years=days_in_years)
                 if exchange in (1, 2) else holidays.country_holidays(country, years=days_in_years))
        closures.extend((exchange, day) for day in dates if start <= day <= END_DATE)
    if closures:
        con.executemany("INSERT INTO holiday VALUES (?, ?)", closures)
    con.execute("""
        CREATE TEMP TABLE sessions_by_exchange AS
        SELECT exchange_id, day::DATE AS trade_date
        FROM exchange CROSS JOIN generate_series(?::DATE, ?::DATE, INTERVAL 1 DAY) t(day)
        ANTI JOIN holiday h USING (exchange_id, day)
        WHERE isodow(day) <= 5;
    """, [start, END_DATE])
    con.execute("""
        CREATE TEMP TABLE trading_day AS
        SELECT trade_date, (row_number() OVER (ORDER BY trade_date)-1)::INTEGER AS day_id
        FROM (SELECT DISTINCT trade_date FROM sessions_by_exchange
              JOIN (SELECT DISTINCT exchange_id FROM security) avail USING (exchange_id));
        CREATE TEMP TABLE day_factor AS
        SELECT day_id, market, normal_at(day_id,market,'market-shock') AS shock
        FROM trading_day CROSS JOIN range(1,4) m(market);
        CREATE TEMP TABLE liquidity AS
        SELECT security_id, xp.market,
               greatest(2000.0, 125000 * exp(1.35 * normal_at(security_id,0,'average-volume'))) AS avg_volume,
               0.75 + 0.6 * uniform_at(security_id,0,'beta') AS beta,
               0.62 * volatility * exp(0.35 * normal_at(security_id,0,'idio-vol')) AS idio_vol,
               sector_id,
               (200000 + 1800000 * uniform_at(security_id,0,'initial-price'))
                 * CASE WHEN s.currency='JPY' THEN 100 ELSE 1 END AS start_ticks
        FROM security s JOIN sector_profile USING (sector) JOIN exchange_profile xp USING (exchange_id);
        CREATE TEMP TABLE market_day AS
        WITH moves AS MATERIALIZED (
            SELECT s.security_id, d.trade_date, d.day_id, e.open_time::TIME AS opens, e.close_time::TIME AS closes,
                   l.start_ticks, l.avg_volume, l.market,
                   0.0125 * l.beta * z.shock + 0.006 * normal_at(d.day_id,l.sector_id,'sector-shock')
                       + l.idio_vol * normal_at(s.security_id,d.day_id,'stock-shock') AS log_return
            FROM security s JOIN exchange e USING (exchange_id) JOIN liquidity l USING (security_id)
            JOIN sessions_by_exchange x USING (exchange_id) JOIN trading_day d USING (trade_date)
            JOIN day_factor z ON z.day_id=d.day_id AND z.market=l.market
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
        SELECT security_id, trade_date, day_id, market, avg_volume, open_ticks, close_ticks,
               greatest(1, least(open_ticks, close_ticks) -
                   greatest(2, round(open_ticks * (0.001 + 0.015 * uniform_at(security_id,day_id,'day-low')))::BIGINT)) AS low_ticks,
               greatest(open_ticks, close_ticks) +
                   greatest(2, round(open_ticks * (0.001 + 0.015 * uniform_at(security_id,day_id,'day-high')))::BIGINT) AS high_ticks,
               trade_date + opens AS open_ts,
               date_diff('microsecond', trade_date + opens, trade_date + closes) AS session_us,
               greatest(100, (avg_volume * exp(0.30 * normal_at(security_id,day_id,'daily-volume')))::BIGINT) AS volume
        FROM sessions ORDER BY security_id, trade_date;

        CREATE TABLE daily_price AS
        SELECT security_id, trade_date, (open_ticks * 0.0001)::DECIMAL(18,4) AS open,
               (high_ticks * 0.0001)::DECIMAL(18,4) AS high, (low_ticks * 0.0001)::DECIMAL(18,4) AS low,
               (close_ticks * 0.0001)::DECIMAL(18,4) AS close,
               (close_ticks * 0.0001)::DECIMAL(18,4) AS adj_close, volume
        FROM market_day;
    """)
    days, quote_count, trade_count, home_share, correlation = build_intraday(con, args)
    code, currency, orders, filled = con.execute("""
        SELECT code, e.currency, count(*), count(*) FILTER (WHERE status = 'FILLED')
        FROM trade JOIN security USING (security_id) JOIN exchange e USING (exchange_id)
        GROUP BY code, e.currency ORDER BY count(*) DESC, code LIMIT 1
    """).fetchone()
    return {
        "calendar_start": start.isoformat(), "calendar_end": END_DATE.isoformat(), "trading_days": days,
        "realism": {
            "holiday_exchange_dates": len(closures), "quotes": quote_count, "trades": trade_count,
            "actual_average_trades_per_day": trade_count / days,
            "home_region_trade_share": home_share, "average_same_exchange_return_correlation": correlation,
            "region_risk": con.execute("SELECT region, risk_profile, count(*) FROM account GROUP BY ALL ORDER BY ALL").fetchall(),
            "region_currency": con.execute("SELECT region, base_currency, count(*) FROM account GROUP BY ALL ORDER BY ALL").fetchall(),
            "account_type": con.execute("SELECT account_type, count(*) FROM account GROUP BY ALL ORDER BY ALL").fetchall(),
            "openings_in_window": con.execute("SELECT count(*) FROM account WHERE opened_date>=?", [start]).fetchone()[0],
        },
        "example_join": {
            "description": "Trade joined to security and exchange; busiest exchange by order count",
            "exchange": code, "currency": currency, "orders": orders, "filled": filled,
        },
    }


def build_intraday(con, args):
    con.execute("""
        CREATE TEMP TABLE eligible_account AS
        SELECT *, row_number() OVER (ORDER BY opened_date, account_id) AS account_index,
               CASE region WHEN 'North America' THEN 1 WHEN 'Europe' THEN 2 ELSE 3 END AS home
        FROM account;
        CREATE TEMP TABLE trade_validation (violations BIGINT, home_trades BIGINT, trade_rows BIGINT);
        CREATE TEMP TABLE pick_pool AS
        WITH weights AS (
            SELECT day_id, p.pool, security_id,
                   0.97 * avg_volume/sum(avg_volume) OVER w + 0.03/count(*) OVER w AS wt
            FROM market_day CROSS JOIN LATERAL (VALUES (0),(market)) p(pool)
            WINDOW w AS (PARTITION BY day_id,p.pool)
        )
        SELECT day_id, pool, security_id, coalesce(sum(wt) OVER (
            PARTITION BY day_id,pool ORDER BY security_id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ),0.0) AS lower FROM weights;
    """)
    con.execute("""
        CREATE TEMP TABLE draw_day AS
        WITH activity AS (
            SELECT day_id, 0.60 + 0.40 * avg(abs(shock)) AS weight FROM day_factor GROUP BY day_id
        ), counts AS (
            SELECT d.*, (SELECT count(*) FROM eligible_account a WHERE a.opened_date<=d.trade_date) AS eligible,
                   greatest(1, round(? * weight/avg(weight) OVER ())::INTEGER) AS orders
            FROM trading_day d JOIN activity USING (day_id)
        )
        SELECT *, coalesce(sum(orders) OVER (ORDER BY day_id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0)::BIGINT AS first_id
        FROM counts
    """, [args.trades_per_day])
    days, expect_trades, eligible_min = con.execute(
        "SELECT count(*),sum(orders),min(eligible) FROM draw_day").fetchone()
    if not days or not eligible_min:
        raise ValueError("This calendar/seed leaves a trading day with no eligible accounts")
    con.execute("""
        CREATE TEMP TABLE picker AS
        SELECT d.day_id, p.pool, r.ticket, w.security_id
        FROM (SELECT DISTINCT day_id,pool FROM pick_pool) p
        JOIN draw_day d USING (day_id) CROSS JOIN range(4096) r(ticket)
        ASOF JOIN pick_pool w ON w.day_id=d.day_id AND w.pool=p.pool AND (r.ticket + 0.5)/4096.0>=w.lower
    """)
    con.execute("""
        CREATE TABLE quote(security_id INTEGER, quote_ts TIMESTAMP, bid DECIMAL(18,4), ask DECIMAL(18,4),
                           bid_size INTEGER, ask_size INTEGER);
        CREATE TABLE trade(trade_id BIGINT, account_id INTEGER, security_id INTEGER, trade_ts TIMESTAMP,
                           side VARCHAR, quantity INTEGER, price DECIMAL(18,4), fees DECIMAL(18,4), status VARCHAR);
    """)
    batch = 7 if args.size == "large" else 28
    for first in range(0, days, batch):
        bounds = [first, min(days, first + batch)]
        con.execute("""
            CREATE OR REPLACE TEMP TABLE quote_batch AS
            WITH daily AS (
                SELECT *,
                       1.6 * (uniform_at(security_id,day_id,'bridge-one') - 0.5) AS swing,
                       uniform_at(security_id,day_id,'bridge-two') - 0.5 AS sway
                FROM market_day WHERE day_id>=? AND day_id<?
            ), samples AS MATERIALIZED (
                SELECT *, slot, slot::DOUBLE / greatest(?,1) AS u,
                       greatest(1, round(open_ticks * (0.0001 + 0.0005 * uniform_at(security_id,day_id,'spread')))::BIGINT) AS spread
                FROM daily CROSS JOIN range(?) q(slot)
            ), ticks AS (
                SELECT *, greatest(low_ticks, least(high_ticks-1, round(
                                  (1-u) * open_ticks + u * close_ticks + (high_ticks-low_ticks) *
                                  (swing*sin(pi()*u)+sway*sin(2*pi()*u))/3)::BIGINT)) AS bid_ticks
                FROM samples
            )
            SELECT security_id, make_timestamp(epoch_us(open_ts) + floor(u * (session_us-1))::BIGINT) AS quote_ts,
                   (bid_ticks * 0.0001)::DECIMAL(18,4) AS bid,
                   (least(high_ticks,bid_ticks+spread) * 0.0001)::DECIMAL(18,4) AS ask,
                   (100 * (1 + floor(40 * uniform_at(security_id,slot,day_id::VARCHAR || ':bid'))))::INTEGER AS bid_size,
                   (100 * (1 + floor(40 * uniform_at(security_id,slot,day_id::VARCHAR || ':ask'))))::INTEGER AS ask_size
            FROM ticks ORDER BY quote_ts::DATE, security_id, quote_ts;
        """, [*bounds, args.quotes_per_security_day - 1, args.quotes_per_security_day])
        con.execute("INSERT INTO quote SELECT * FROM quote_batch")
        con.execute("""
            CREATE OR REPLACE TEMP TABLE order_batch AS
            WITH ids AS MATERIALIZED (
                SELECT day_id, first_id+i+1 AS trade_id, eligible
                FROM draw_day CROSS JOIN LATERAL range(orders) r(i) WHERE day_id>=? AND day_id<?
            ), clients AS MATERIALIZED (
                SELECT ids.*, account_id, account_type, home
                FROM ids JOIN eligible_account a
                ON a.account_index=1+floor(pow(uniform_at(trade_id,0,'client'),3)*eligible)::BIGINT
            ), pools AS (
                SELECT *, CASE WHEN uniform_at(trade_id,0,'home')<0.59 THEN home ELSE 0 END AS pool,
                       floor(4096*uniform_at(trade_id,0,'security-ticket'))::BIGINT AS ticket FROM clients
            ), chosen AS (
                SELECT p.trade_id,p.account_id,p.account_type, p.day_id, coalesce(h.security_id,g.security_id) AS security_id
                FROM pools p JOIN picker g ON g.day_id=p.day_id AND g.pool=0 AND g.ticket=p.ticket
                LEFT JOIN picker h ON p.pool<>0 AND h.day_id=p.day_id AND h.pool=p.pool AND h.ticket=p.ticket
            )
            SELECT trade_id,account_id,security_id,
                   make_timestamp(epoch_us(open_ts)+least(session_us-1,floor(session_us *
                      pow(sin(pi()/2 * uniform_at(trade_id,0,'trade-time')),2))::BIGINT)) AS trade_ts,
                   CASE WHEN uniform_at(trade_id,0,'side')<0.51 THEN 'BUY' ELSE 'SELL' END AS side,
                   (1+floor((CASE WHEN account_type='institutional' THEN 20000 ELSE 2000 END) *
                       pow(uniform_at(trade_id,0,'quantity'),2)))::INTEGER AS quantity,
                   CASE WHEN uniform_at(trade_id,0,'order-status')<0.025 THEN 'CANCELED' ELSE 'FILLED' END AS status
            FROM chosen JOIN market_day USING (day_id,security_id);
        """, bounds)
        con.execute("""
            CREATE OR REPLACE TEMP TABLE trade_batch AS
            WITH priced AS (
                SELECT o.*, (bid+(ask-bid)*uniform_at(trade_id,0,'fill'))::DECIMAL(18,4) AS price
                FROM order_batch o ASOF JOIN quote_batch q ON q.security_id=o.security_id AND o.trade_ts>=q.quote_ts
            )
            SELECT trade_id,account_id,security_id,trade_ts,side,quantity,price,
                   CASE WHEN status='CANCELED' THEN 0
                        ELSE greatest(0.25, 0.00045*quantity*price) END::DECIMAL(18,4) AS fees,status
            FROM priced ORDER BY trade_id;
            INSERT INTO trade SELECT * FROM trade_batch;
            INSERT INTO trade_validation
            SELECT count(*) FILTER (WHERE q.quote_ts IS NULL OR q.quote_ts::DATE<>t.trade_ts::DATE
                                    OR NOT(t.price BETWEEN q.bid AND q.ask)),
                   count(*) FILTER (WHERE t.home=x.market), count(*)
            FROM (SELECT t.*, a.home FROM trade_batch t JOIN eligible_account a USING (account_id)) AS t
            ASOF LEFT JOIN quote_batch q ON q.security_id=t.security_id AND t.trade_ts>=q.quote_ts
            JOIN liquidity x ON x.security_id=t.security_id;
        """)
        if args.size == "large" and (first // batch % 10 == 9 or bounds[1] == days):
            print(f"finance: {bounds[1]}/{days} trading days built; ASOF prices checked.", flush=True)

    quote_count, trade_count, home = con.execute("""
        SELECT (SELECT count(*) FROM quote), sum(trade_rows), sum(home_trades)::DOUBLE/sum(trade_rows)
        FROM trade_validation
    """).fetchone()
    expected_quotes = con.execute("SELECT count(*) * ? FROM market_day", [args.quotes_per_security_day]).fetchone()[0]
    if (quote_count, trade_count) != (expected_quotes, expect_trades):
        raise ValueError("Missing or duplicate quotes/trades compared with the trading calendars and counts")
    correlation = con.execute("""
        WITH sample AS (
            SELECT security_id, exchange_id FROM security
            QUALIFY row_number() OVER (PARTITION BY exchange_id ORDER BY hash(security_id))<=12
        ), returns AS (
            SELECT security_id, exchange_id, trade_date,
                   ln(close::DOUBLE / lag(close::DOUBLE) OVER (PARTITION BY security_id ORDER BY trade_date)) AS r
            FROM daily_price JOIN sample USING (security_id)
        )
        SELECT avg(pair_corr) FROM (
            SELECT corr(a.r,b.r) AS pair_corr FROM returns a JOIN returns b
            ON a.exchange_id=b.exchange_id AND a.trade_date=b.trade_date AND a.security_id<b.security_id
            GROUP BY a.security_id,b.security_id
        )
    """).fetchone()[0]
    if not (home is not None and 0.60 <= home <= 0.80):
        raise ValueError(f"Home-region trade share outside [0.60, 0.80]: {home}")
    if not (correlation is not None and correlation > 0.1):
        raise ValueError(f"Mean same-exchange stock return correlation must exceed 0.1: {correlation}")
    return days, quote_count, trade_count, home, correlation


def main():
    ap = parser(__doc__)
    ap.add_argument("--securities", type=positive_int, default=500)
    ap.add_argument("--accounts", type=positive_int, default=20000)
    ap.add_argument("--days", type=positive_int, default=730)
    ap.add_argument("--trades-per-day", type=positive_int, help="Average orders/day (default 10000 small, 470000 large)")
    ap.add_argument("--quotes-per-security-day", type=positive_int, help="Quotes per session (default 25 small, 1175 large)")
    args = ap.parse_args()
    if args.trades_per_day is None:
        args.trades_per_day = 470000 if args.size == "large" else 10000
    if args.quotes_per_security_day is None:
        args.quotes_per_security_day = 1175 if args.size == "large" else 25
    if args.days > END_DATE.toordinal():
        ap.error("calendar starts before year 1")
    generate(args, dataset="finance", title="Finance and trading (synthetic)", build=build,
             keys=KEYS, relationships=RELATIONSHIPS, rules=RULES)


if __name__ == "__main__":
    main()
