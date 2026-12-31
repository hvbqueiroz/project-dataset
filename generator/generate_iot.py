"""Generate synthetic manufacturing and IoT data in the five Project Dataset formats.

Site mix plant/warehouse/cold 50/30/20%. Device allocation weights are 2.8/1.5/1
with 0.75 lognormal dispersion. Model weights (% within site type):
  cold: T-10 47, T-20 40, W-25 8, W-90 4, W-240 1.
  warehouse: T-50 52, V-15/30/60/80 8/5/3/2, W-25/90/240 15/12/3.
  plant: T-90 18, V-15/30/60/80 9/7/6/6, P-100/400/800/900 5/5/6/5,
         W-25/90/240 5/12/16.
5% retire 25-90% through the window; 80% have current firmware. Baselines are
25-75% into the normal range (24-32% for plant power/vibration). The latter
gain 48% of normal range during local weekday hours 06:00-17:59, and 4% during
other weekdays. Daily cycle 3.5%, smooth waves 2.5/1.3% at 705/285 minute
periods, noise at most 0.8%.
Per-device budgets: about 1% outage and 0.5% observed anomaly slots. Outages
split across 5-10 Pareto-weighted episodes (shape 1.3, 5 min-12 h); anomalies
split across 2-4 episodes (15 min-6 h), half high, with peak 9-27% of range
beyond the limit. Use a slow drift, a rounded spike, or a short plateau.
Peak deviation >=18% is critical. Offline alerts cover >=30 missing minutes.
92% of alerts acknowledged. Delay multipliers: night 2.4x, weekend 1.6x,
critical 4 minutes base, warning 15, offline 20; jitter 0.5-2x. After
acknowledgement 86% are resolved, 1-120 minutes after acknowledgement or
the end of the event, whichever is later.
Wireless batteries start 58-100% and drain 0.6-2.1 points/day; if under 22,
replace the next day and reset to 98-100%. Wireless RSSI nominal -51..-86 dBm;
suspect probability starts at 1.2%, plus 18 points below battery 25% and 26
points for RSSI <= -84. Out-of-range readings are bad.
Calibration every 90 days with independent +/-7-day jitter and phase; 30%
of eligible critical alerts cause repair 1-3 days later.
"""

from __future__ import annotations

from datetime import date, timedelta
from math import ceil
from random import Random

import pyarrow as pa

from synthetic_common import KEY_BATCH_ROWS, generate, parser, positive_int, relationship

END_EXCLUSIVE = date(2027, 1, 1)
KEYS = {
    "site": ["site_id"],
    "device_model": ["model_id"],
    "device": ["device_id"],
    "reading": ["device_id", "reading_ts"],
    "alert": ["alert_id"],
    "maintenance": ["maintenance_id"],
}
RELATIONSHIPS = [
    relationship("device_site", "device", ["site_id"], "site", ["site_id"]),
    relationship("device_model", "device", ["model_id"], "device_model", ["model_id"]),
    relationship("reading_device", "reading", ["device_id"], "device", ["device_id"]),
    relationship("alert_device", "alert", ["device_id"], "device", ["device_id"]),
    relationship("maintenance_device", "maintenance", ["device_id"], "device", ["device_id"]),
    relationship("alert_reading", "alert", ["device_id", "reading_ts"], "reading", ["device_id", "reading_ts"]),
]
RULES = {
    "duplicate serials": "SELECT count(*) - count(DISTINCT serial) FROM device",
    "device status and retirement disagree": """
        SELECT count(*) FROM device WHERE (status = 'retired') IS DISTINCT FROM (retired_at IS NOT NULL)
    """,
    "readings outside the device lifetime": """
        SELECT count(*) FROM reading JOIN device USING (device_id)
        WHERE reading_ts::DATE < installed_date OR reading_ts >= retired_at
    """,
    "invalid reading JSON payloads": """
        SELECT count(*) FROM reading WHERE payload IS NULL OR NOT json_valid(payload) OR strlen(payload) >= 8000
    """,
    "invalid reading battery or quality": """
        SELECT count(*) FROM reading WHERE battery_pct NOT BETWEEN 0 AND 100 OR quality NOT IN ('good', 'suspect', 'bad')
    """,
    "high or low alerts without the triggering outlier": """
        SELECT count(*) FROM alert JOIN reading USING (device_id, reading_ts)
        JOIN device USING (device_id) JOIN device_model USING (model_id)
        WHERE alert_type <> 'offline'
          AND NOT ((alert_type = 'high' AND value > normal_max) OR (alert_type = 'low' AND value < normal_min))
    """,
    "offline alerts not anchored before a gap": """
        SELECT count(*) FROM (SELECT device_id, reading_ts FROM alert WHERE alert_type = 'offline') a
        ANTI JOIN reading_gap g USING (device_id, reading_ts)
    """,
    "alert timestamps out of sequence": """
        SELECT count(*) FROM alert
        WHERE acknowledged_ts < reading_ts OR resolved_ts < acknowledged_ts
    """,
    "wired devices with battery or RSSI": """
        SELECT sum(wired_payload_violations) FROM reading_validation
    """,
    "alert episodes incorrectly counted or anchored": """
        WITH expected AS (
            SELECT device_id,reading_ts,alert_type FROM observed_episode
            UNION ALL
            SELECT device_id,reading_ts,'offline' FROM reading_gap
        ), actual AS (SELECT device_id,reading_ts,alert_type FROM alert)
        SELECT count(*) FROM (
            (SELECT * FROM expected EXCEPT ALL SELECT * FROM actual)
            UNION ALL
            (SELECT * FROM actual EXCEPT ALL SELECT * FROM expected)
        )
    """,
    "documented site and sensor combinations disagree": """
        WITH expected AS (
            SELECT DISTINCT site_type,sensor_type FROM site_model JOIN device_model USING (model_id)
        ), actual AS (
            SELECT DISTINCT site_type,sensor_type FROM device JOIN site USING(site_id) JOIN device_model USING(model_id)
        )
        SELECT count(*) FROM (
            (SELECT * FROM expected EXCEPT SELECT * FROM actual)
            UNION ALL
            (SELECT * FROM actual EXCEPT SELECT * FROM expected)
        )
    """,
    "one device count for every site": """
        SELECT (min(n)=max(n))::INTEGER FROM (
            SELECT count(device_id) AS n FROM site LEFT JOIN device USING(site_id) GROUP BY site_id
        )
    """,
    "plant power weekday/weekend ratio at or below 1.3": """
        SELECT (coalesce(sum(weekday_power)/nullif(sum(weekday_n),0)
                    / nullif(sum(weekend_power)/nullif(sum(weekend_n),0),0),0)<=1.3)::INTEGER
        FROM reading_validation
    """,
    "out-of-range share outside 0.3-0.7 percent": """
        SELECT (sum(outliers)/sum(readings) NOT BETWEEN 0.003 AND 0.007)::INTEGER
        FROM reading_validation
    """,
    "missing share outside 0.5-1.5 percent": """
        WITH capacity AS (SELECT sum(active_slots) AS slots FROM device_window)
        SELECT ((slots-readings)/slots NOT BETWEEN 0.005 AND 0.015)::INTEGER
        FROM capacity, (SELECT sum(readings) AS readings FROM reading_validation)
    """,
    "episode lengths outside configured bounds": "SELECT sum(invalid_lengths) FROM reading_validation",
}


def build_dimensions(con, args, start, slots, step_us):
    con.execute("""
        CREATE TABLE site AS
        WITH cities AS (
            SELECT * FROM (VALUES
                (0,'US','Detroit',42.3314,-83.0458,'America/Detroit'),
                (1,'CA','Toronto',43.6532,-79.3832,'America/Toronto'),
                (2,'US','Phoenix',33.4484,-112.0740,'America/Phoenix'),
                (3,'MX','Monterrey',25.6866,-100.3161,'America/Monterrey'),
                (4,'GB','Birmingham',52.4862,-1.8904,'Europe/London'),
                (5,'DE','Berlin',52.5200,13.4050,'Europe/Berlin'),
                (6,'PL','Wroclaw',51.1079,17.0385,'Europe/Warsaw'),
                (7,'FR','Lyon',45.7640,4.8357,'Europe/Paris'),
                (8,'SE','Gothenburg',57.7089,11.9746,'Europe/Stockholm'),
                (9,'ES','Valencia',39.4699,-0.3763,'Europe/Madrid'),
                (10,'IT','Turin',45.0703,7.6869,'Europe/Rome'),
                (11,'CZ','Brno',49.1951,16.6068,'Europe/Prague'),
                (12,'JP','Nagoya',35.1815,136.9066,'Asia/Tokyo'),
                (13,'KR','Ulsan',35.5384,129.3114,'Asia/Seoul'),
                (14,'IN','Pune',18.5204,73.8567,'Asia/Kolkata'),
                (15,'SG','Singapore',1.3521,103.8198,'Asia/Singapore'),
                (16,'AU','Melbourne',-37.8136,144.9631,'Australia/Melbourne'),
                (17,'BR','Curitiba',-25.4284,-49.2733,'America/Sao_Paulo'),
                (18,'ZA','Durban',-29.8587,31.0218,'Africa/Johannesburg'),
                (19,'US','Seattle',47.6062,-122.3321,'America/Los_Angeles')
            ) v(city_id, country, city, latitude, longitude, timezone)
        )
        , typed AS (
            SELECT i, CASE WHEN uniform_at(i,0,'site-type')<0.50 THEN 'plant'
                           WHEN uniform_at(i,0,'site-type')<0.80 THEN 'warehouse' ELSE 'cold storage' END AS site_type
            FROM range(1, ?) r(i)
        )
        SELECT i::INTEGER AS site_id, printf('%s %s %d', city,site_type,
                    row_number() OVER (PARTITION BY city,site_type ORDER BY i)) AS name,
               country, city, latitude::DECIMAL(9,4) AS latitude, longitude::DECIMAL(9,4) AS longitude,
               timezone, site_type
        FROM typed JOIN cities c ON (i - 1) % 20 = c.city_id
        ORDER BY site_id
    """, [args.sites + 1])
    con.execute("""
        CREATE TABLE device_model AS
        SELECT model_id, manufacturer, model_name, sensor_type, unit,
               normal_min::DECIMAL(18,4) AS normal_min, normal_max::DECIMAL(18,4) AS normal_max, firmware_latest
        FROM (VALUES
            (1, 'Atlas Sensors', 'T-10', 'temperature', 'C', -24.0, -16.0, '2.3.1'),
            (2, 'Atlas Sensors', 'T-20', 'temperature', 'C', 2.0, 8.0, '2.3.1'),
            (3, 'Northstar Instruments', 'T-50', 'temperature', 'C', 16.0, 32.0, '3.2.0'),
            (4, 'Northstar Instruments', 'T-90', 'temperature', 'C', 60.0, 95.0, '3.2.0'),
            (5, 'Meridian Controls', 'V-15', 'vibration', 'mm/s', 0.1, 4.0, '2.1.4'),
            (6, 'Meridian Controls', 'V-30', 'vibration', 'mm/s', 0.5, 8.0, '2.1.4'),
            (7, 'Atlas Sensors', 'V-60', 'vibration', 'g', 0.2, 2.0, '2.4.0'),
            (8, 'Northstar Instruments', 'V-80', 'vibration', 'g', 0.2, 3.2, '3.2.0'),
            (9, 'Forge Telemetry', 'P-100', 'pressure', 'kPa', 80.0, 120.0, '2.8.2'),
            (10, 'Forge Telemetry', 'P-400', 'pressure', 'kPa', 220.0, 410.0, '2.8.2'),
            (11, 'Atlas Sensors', 'P-800', 'pressure', 'kPa', 400.0, 780.0, '2.4.0'),
            (12, 'Meridian Controls', 'P-900', 'pressure', 'kPa', 600.0, 910.0, '2.1.4'),
            (13, 'Forge Telemetry', 'W-25', 'power', 'kW', 1.0, 24.0, '2.8.2'),
            (14, 'Northstar Instruments', 'W-90', 'power', 'kW', 10.0, 88.0, '3.2.0'),
            (15, 'Meridian Controls', 'W-240', 'power', 'kW', 70.0, 225.0, '2.1.4')
        ) v(model_id, manufacturer, model_name, sensor_type, unit, normal_min, normal_max, firmware_latest)
    """)
    con.execute("""
        CREATE TEMP TABLE site_model AS
        SELECT *, coalesce(sum(weight) OVER (
            PARTITION BY site_type ORDER BY model_id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ),0) / 100.0 AS lower FROM (VALUES
            ('cold storage',1,47),('cold storage',2,40),('cold storage',13,8),('cold storage',14,4),('cold storage',15,1),
            ('warehouse',3,52),('warehouse',5,8),('warehouse',6,5),('warehouse',7,3),('warehouse',8,2),
            ('warehouse',13,15),('warehouse',14,12),('warehouse',15,3),
            ('plant',4,18),('plant',5,9),('plant',6,7),('plant',7,6),('plant',8,6),
            ('plant',9,5),('plant',10,5),('plant',11,6),('plant',12,5),
            ('plant',13,5),('plant',14,12),('plant',15,16)
        ) v(site_type,model_id,weight);
        CREATE TEMP TABLE site_weight AS
        WITH weights AS (
            SELECT site_id,site_type,
                   (CASE site_type WHEN 'plant' THEN 2.8 WHEN 'warehouse' THEN 1.5 ELSE 1 END)
                   * exp(0.75*normal_at(site_id,0,'site-size')) AS w
            FROM site
        )
        SELECT *, coalesce(sum(w) OVER (ORDER BY site_id ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0)
                  / sum(w) OVER () AS lower FROM weights;
    """)
    con.execute("""
        CREATE TEMP TABLE device_window AS
        WITH ids AS (
            SELECT i::INTEGER AS device_id, uniform_at(i,0,'device-site') AS where_to,
                   uniform_at(i,0,'device-model') AS model_draw FROM range(1, ?) r(i)
        ), located AS (
            SELECT ids.*, s.site_id,s.site_type FROM ids ASOF JOIN site_weight s ON ids.where_to>=s.lower
        )
        SELECT d.device_id,d.site_id,m.model_id,
               CASE WHEN ? > 1 AND uniform_at(d.device_id,0,'retire') < 0.05 THEN
                   least(? - 1, greatest(1, floor(? * (0.25 + 0.65 * uniform_at(d.device_id,0,'retire-date')))::BIGINT))
                   ELSE ? END AS active_slots
        FROM located d ASOF JOIN site_model m ON d.site_type=m.site_type AND d.model_draw>=m.lower
    """, [args.devices + 1, slots, slots, slots, slots])
    con.execute("""
        CREATE TABLE device AS
        SELECT device_id, printf('PD-IOT-%07d', device_id) AS serial, site_id, model_id,
               ?::DATE - (1 + floor(uniform_at(device_id,0,'installed') * 1460)::INTEGER) AS installed_date,
               CASE WHEN uniform_at(device_id,0,'firmware') < 0.8 THEN firmware_latest ELSE '1.9.9' END AS firmware_version,
               CASE WHEN active_slots = ? THEN 'active' ELSE 'retired' END AS status,
               CASE WHEN active_slots < ?
                    THEN make_timestamp(epoch_us(?::TIMESTAMP) + active_slots * ?) END AS retired_at
        FROM device_window JOIN device_model USING (model_id) ORDER BY device_id
    """, [start, slots, slots, start, step_us])


def episode_lengths(rng, budget, min_length, max_length, count, heavy_tail=False):
    if budget < min_length:
        return []
    count = max(ceil(budget / max_length), min(count, budget // min_length))
    weights = [rng.paretovariate(1.3) if heavy_tail else rng.uniform(0.5, 1.5) for _ in range(count)]
    lengths = [min_length] * count
    remaining = budget - count * min_length
    while remaining:
        total = sum(weight for length, weight in zip(lengths, weights) if length < max_length)
        initial = remaining
        for i, weight in enumerate(weights):
            extra = min(max_length-lengths[i], remaining, max(1, int(initial*weight/total)))
            lengths[i] += extra
            remaining -= extra
    return lengths


def build_segments(con, args):
    step = args.interval_seconds
    minimum_gap, maximum_gap = ceil(300/step), 43200//step
    minimum_anomaly, maximum_anomaly = ceil(900/step), 21600//step
    ids, starts, ends, kinds, profiles, peaks = ([] for _ in range(6))

    def add(device, first, end, kind=0, profile=0, peak=0.0):
        ids.append(device)
        starts.append(first)
        ends.append(end)
        kinds.append(kind)
        profiles.append(profile)
        peaks.append(peak)

    for device, slots in con.execute("SELECT device_id,active_slots FROM device_window ORDER BY device_id").fetchall():
        rng = Random(f"{args.seed}:episodes:{device}")
        absent = round(slots*0.01)
        outages = episode_lengths(rng, absent, minimum_gap, maximum_gap, rng.randint(5, 10), True)
        anomalies = episode_lengths(rng, round((slots-sum(outages))*0.005),
                                   minimum_anomaly, maximum_anomaly, rng.randint(2, 4))
        events = [(n, 2, 0, 0.0) for n in outages]
        events.extend((n, rng.choice((-1, 1)), rng.randrange(3), rng.uniform(0.09, 0.27)) for n in anomalies)
        rng.shuffle(events)
        slack = slots - sum(event[0] for event in events) - len(events) - 1
        cursor = previous = 0
        for i, (n, kind, profile, peak) in enumerate(events):
            # Stagger events around their lifetime strata, with a normal slot on both sides.
            first = cursor + 1 + rng.randint(slack*i//len(events), slack*(i+1)//len(events))
            add(device, previous, first)
            add(device, first, first+n, kind, profile, peak)
            previous = first+n
            cursor += n+1
        add(device, previous, slots)
    con.register("segment_input", pa.table({
        "device_id": pa.array(ids, type=pa.int32()), "first_slot": pa.array(starts, type=pa.int64()),
        "end_slot": pa.array(ends, type=pa.int64()), "kind": pa.array(kinds, type=pa.int8()),
        "profile": pa.array(profiles, type=pa.int8()), "peak": peaks,
    }))
    con.execute("CREATE TEMP TABLE segment AS SELECT * FROM segment_input")
    con.unregister("segment_input")


def build_readings(con, args, start, slots, step_us):
    build_segments(con, args)
    large = args.size == "large"
    batch_size = max(1, KEY_BATCH_ROWS // slots)
    step = args.interval_seconds
    con.execute("""
        CREATE TEMP TABLE device_profile AS
        WITH profile AS (
            SELECT d.device_id, d.site_id, firmware_version, active_slots, timezone, installed_date, retired_at,
                   sensor_type IN ('temperature','vibration') AS wireless,
                   site_type='plant' AND sensor_type IN ('power','vibration') AS shifted,
                   site_type='plant' AND sensor_type='power' AS plant_power,
                   normal_min::DOUBLE AS lo, normal_max::DOUBLE AS hi
            FROM device d JOIN device_window USING (device_id,site_id,model_id)
            JOIN device_model USING (model_id) JOIN site USING(site_id)
        ), draws AS (
            SELECT *, CASE WHEN shifted THEN 0.24+0.08*uniform_at(device_id,0,'baseline')
                           ELSE 0.25+0.50*uniform_at(device_id,0,'baseline') END AS baseline,
                   58+42*uniform_at(device_id,0,'charge') AS charge,
                   0.6+1.5*uniform_at(device_id,0,'drain') AS drain,
                   98+2*uniform_at(device_id,0,'reset') AS reset_charge,
                   -51-35*uniform_at(device_id,0,'rssi') AS signal,
                   2*pi()*uniform_at(device_id,0,'phase-1') AS phase1,
                   2*pi()*uniform_at(device_id,0,'phase-2') AS phase2,
                   2*pi()*uniform_at(device_id,0,'phase-3') AS phase3
            FROM profile
        )
        SELECT *, (ceil((charge-22)/drain)::BIGINT+1)*86400 AS first_replacement,
                  (ceil((reset_charge-22)/drain)::BIGINT+1)*86400 AS replacement_period
        FROM draws
    """)
    con.execute("""
        CREATE TEMP TABLE site_clock AS
        WITH clocks AS (
            SELECT site_id, slot, make_timestamp(epoch_us(?::TIMESTAMP)+slot*?) AS reading_ts,
                   timezone(site.timezone, timezone('UTC',reading_ts)) AS local_ts
            FROM site CROSS JOIN range(?) r(slot)
        )
        SELECT site_id,slot,reading_ts,
               2*pi()*date_diff('second',date_trunc('day',local_ts),local_ts)/86400 AS angle,
               isodow(local_ts)>=6 AS weekend,
               CASE WHEN weekend THEN 0 WHEN hour(local_ts) BETWEEN 6 AND 17 THEN 0.48 ELSE 0.04 END AS shift
        FROM clocks
    """, [start, step_us, slots])
    readings = """
        WITH expanded AS (
            SELECT s.*,p.* EXCLUDE(device_id),c.slot,c.reading_ts,c.angle,c.shift,c.weekend,
                   c.slot*? AS seconds, (c.slot-first_slot+1)::DOUBLE/(end_slot-first_slot) AS progress
            FROM (SELECT * FROM segment WHERE device_id>=? AND device_id<? AND kind<>2) s
            CROSS JOIN LATERAL range(first_slot,end_slot) r(slot)
            JOIN device_profile p USING(device_id)
            JOIN site_clock c ON p.site_id=c.site_id AND c.slot=r.slot
        ), signals AS (
            SELECT *, CASE WHEN kind=0 THEN
                       lo+(hi-lo)*(baseline+CASE WHEN shifted THEN shift ELSE 0 END
                         +0.035*sin(angle+phase1)+0.025*sin(2*pi()*seconds/42300+phase2)
                         +0.013*sin(2*pi()*seconds/17100+phase3)
                         +0.016*(uniform_at(device_id,slot,'noise')-0.5))
                   ELSE CASE WHEN kind=1 THEN hi ELSE lo END + kind*(hi-lo)*
                        (0.03+(peak-0.03)*CASE profile WHEN 0 THEN progress
                                             WHEN 1 THEN sin(pi()*progress) ELSE least(1,4*progress) END)
                   END::DECIMAL(18,4) AS value,
                   CASE WHEN wireless THEN
                       round(CASE WHEN seconds<first_replacement THEN charge-drain*seconds/86400
                                  ELSE reset_charge-drain*((seconds-first_replacement)%replacement_period)/86400 END)::INTEGER
                   END AS battery_pct,
                   CASE WHEN wireless THEN round(signal+2*sin(angle+phase1)
                                          +6*(uniform_at(device_id,slot,'rssi-noise')-0.5))::INTEGER END AS rssi
            FROM expanded
        )
        SELECT device_id,reading_ts,value,
               CASE WHEN value<lo OR value>hi THEN 'bad'
                    WHEN uniform_at(device_id,slot,'quality') <
                         0.012+CASE WHEN battery_pct<25 THEN 0.18 ELSE 0 END
                              +CASE WHEN rssi<=-84 THEN 0.26 ELSE 0 END THEN 'suspect'
                    ELSE 'good' END AS quality,
               battery_pct, CASE WHEN wireless THEN printf('{"rssi":%d,"fw":"%s","tags":["line-%d"]}',
                        rssi,firmware_version,1+(device_id-1)%8)
                    ELSE printf('{"fw":"%s","tags":["line-%d"]}',firmware_version,1+(device_id-1)%8) END AS payload
        FROM signals ORDER BY device_id,reading_ts
    """
    con.execute("""
        CREATE TEMP TABLE reading_gap (device_id INTEGER, reading_ts TIMESTAMP, end_ts TIMESTAMP);
        CREATE TEMP TABLE observed_episode (device_id INTEGER, reading_ts TIMESTAMP, end_ts TIMESTAMP,
                    alert_type VARCHAR, peak DOUBLE);
    """)
    for batch, first in enumerate(range(1, args.devices + 1, batch_size)):
        upper = min(first + batch_size, args.devices + 1)
        readings_target = "INSERT INTO reading" if batch else "CREATE TABLE reading AS"
        con.execute(f"{readings_target} {readings}", [step, first, upper])
        con.execute("""
            CREATE OR REPLACE TEMP TABLE actual_gaps AS
            WITH following AS (
                SELECT device_id,reading_ts, lead(reading_ts) OVER (PARTITION BY device_id ORDER BY reading_ts) AS end_ts
                FROM reading WHERE device_id>=? AND device_id<?
            )
            SELECT *, date_diff('second',reading_ts,end_ts)-? AS seconds FROM following
            WHERE seconds>0
        """, [first, upper, step])
        con.execute("INSERT INTO reading_gap SELECT device_id,reading_ts,end_ts FROM actual_gaps WHERE seconds>=1800")
        con.execute("""
            CREATE OR REPLACE TEMP TABLE actual_episodes AS
            WITH bounds AS (
                SELECT r.device_id,reading_ts,
                       CASE WHEN value>hi THEN 'high' ELSE 'low' END AS alert_type,
                       greatest(value-hi,lo-value)/(hi-lo) AS deviation
                FROM reading r JOIN device_profile p USING(device_id)
                WHERE r.device_id>=? AND r.device_id<? AND (value<lo OR value>hi)
            ), runs AS (
                SELECT *, epoch_us(reading_ts)-? * row_number() OVER (
                    PARTITION BY device_id,alert_type ORDER BY reading_ts
                ) AS run FROM bounds
            )
            SELECT device_id,min(reading_ts) AS reading_ts,max(reading_ts)+?*INTERVAL 1 SECOND AS end_ts,
                   alert_type,max(deviation) AS peak
            FROM runs GROUP BY device_id,alert_type,run
        """, [first, upper, step_us, step])
        con.execute("INSERT INTO observed_episode SELECT * FROM actual_episodes")
        target = "INSERT INTO reading_validation" if batch else "CREATE TEMP TABLE reading_validation AS"
        con.execute(f"""
            {target} SELECT count(*) AS readings, count(*) FILTER(WHERE value<lo OR value>hi) AS outliers,
                   count(*) FILTER(WHERE NOT wireless AND (battery_pct IS NOT NULL OR json_exists(payload,'$.rssi')))
                       AS wired_payload_violations,
                   count(*) FILTER(WHERE plant_power AND NOT weekend) AS weekday_n,
                   count(*) FILTER(WHERE plant_power AND weekend) AS weekend_n,
                   sum(value) FILTER(WHERE plant_power AND NOT weekend) AS weekday_power,
                   sum(value) FILTER(WHERE plant_power AND weekend) AS weekend_power,
                   (SELECT count(*) FROM actual_gaps WHERE seconds NOT BETWEEN 300 AND 43200)
                        +(SELECT count(*) FROM actual_episodes WHERE date_diff('second',reading_ts,end_ts)
                            NOT BETWEEN 900 AND 21600) AS invalid_lengths
            FROM reading r JOIN device_profile p USING(device_id) JOIN site_clock c
                ON p.site_id=c.site_id AND c.slot=(epoch_us(r.reading_ts)-epoch_us(?::TIMESTAMP))//?
            WHERE r.device_id>=? AND r.device_id<?
        """, [start, step_us, first, upper])
        if large and (batch % 20 == 19 or upper > args.devices):
            print(f"iot: generated readings and checked episodes for {upper - 1:,}/{args.devices:,} devices.", flush=True)


def build_events(con, start, end, step):
    con.execute("""
        CREATE TABLE alert AS
        WITH events AS MATERIALIZED (
            SELECT device_id,reading_ts,end_ts,alert_type,
                   CASE WHEN peak>=0.18 THEN 'critical' ELSE 'warning' END AS severity
            FROM observed_episode
            UNION ALL
            SELECT device_id,reading_ts,end_ts,'offline','info' FROM reading_gap
        ), timing AS (
            SELECT e.*, epoch_us(reading_ts) AS tick,
                   CASE WHEN alert_type='offline' THEN reading_ts+(?+1800)*INTERVAL 1 SECOND
                        ELSE reading_ts END AS detected_ts,
                   timezone(p.timezone,timezone('UTC',detected_ts)) AS local_ts
            FROM events e JOIN device_profile p USING(device_id)
        ), responses AS (
            SELECT *, CASE WHEN uniform_at(device_id,tick,'ack')<0.92 THEN detected_ts+
                   (CASE severity WHEN 'critical' THEN 4 WHEN 'warning' THEN 15 ELSE 20 END
                    * CASE WHEN hour(local_ts) BETWEEN 6 AND 17 THEN 1 ELSE 2.4 END
                    * CASE WHEN isodow(local_ts)>=6 THEN 1.6 ELSE 1 END
                    * (0.5+1.5*uniform_at(device_id,tick,'ack-delay')))::BIGINT*INTERVAL 1 MINUTE END AS acknowledged_ts
            FROM timing
        )
        SELECT row_number() OVER (ORDER BY device_id, reading_ts, alert_type) AS alert_id,
               device_id, reading_ts, alert_type, severity, acknowledged_ts,
               CASE WHEN acknowledged_ts IS NOT NULL AND uniform_at(device_id,tick,'resolve')<0.86
                    THEN greatest(acknowledged_ts,end_ts)
                      +(1+floor(120*uniform_at(device_id,tick,'resolve-delay')))::BIGINT*INTERVAL 1 MINUTE END AS resolved_ts
        FROM responses ORDER BY alert_id
    """, [step])
    con.execute("""
        CREATE TABLE maintenance AS
        WITH events AS (
            SELECT device_id, ?::DATE+(cycle*90+floor(90*uniform_at(device_id,0,'calibration-phase'))::BIGINT
                         +floor(15*uniform_at(device_id,cycle,'calibration-jitter'))::BIGINT-7)::INTEGER AS performed_date,
                   'calibration' AS kind,cycle AS event_key
            FROM device_profile CROSS JOIN range(-1,?) r(cycle)
            UNION ALL
            SELECT device_id,reading_ts::DATE+(1+floor(3*uniform_at(device_id,alert_id,'repair-delay')))::INTEGER,
                   'repair',epoch_us(reading_ts)
            FROM alert WHERE severity='critical' AND uniform_at(device_id,epoch_us(reading_ts),'repair')<0.30
            UNION ALL
            SELECT p.device_id,?::DATE+(sec//86400)::INTEGER,'replacement',sec
            FROM (SELECT * FROM device_profile WHERE wireless) p,
                 LATERAL range(first_replacement,active_slots*?,replacement_period) r(sec)
        ), eligible AS (
            SELECT e.* FROM events e JOIN device_profile p USING(device_id)
            WHERE performed_date>=?::DATE AND performed_date<?::DATE
              AND (retired_at IS NULL OR performed_date<=retired_at::DATE)
        )
        SELECT row_number() OVER (ORDER BY device_id,performed_date,kind,event_key) AS maintenance_id,device_id,
               performed_date,kind,
               printf('TECH-%03d',1+floor(48*uniform_at(device_id,event_key,kind||':technician'))::INTEGER) AS technician,
               (CASE kind WHEN 'calibration' THEN 65 WHEN 'repair' THEN 180 ELSE 440 END
                *(0.75+0.5*uniform_at(device_id,event_key,kind||':cost')))::DECIMAL(18,4) AS cost
        FROM eligible ORDER BY maintenance_id
    """, [start, ceil((end-start).days/90)+1, start, step, start, end])


def build(con, args):
    if args.size == "large":
        con.execute("SET threads = 4")
    start = END_EXCLUSIVE - timedelta(days=args.days)
    slots = (args.days * 86400 + args.interval_seconds - 1) // args.interval_seconds
    step_us = args.interval_seconds * 1_000_000
    build_dimensions(con, args, start, slots, step_us)
    build_readings(con, args, start, slots, step_us)
    build_events(con, start, END_EXCLUSIVE, args.interval_seconds)
    expected = con.execute("SELECT sum(active_slots) FROM device_window").fetchone()[0]
    readings, outliers, ratio = con.execute("""
        SELECT sum(readings),sum(outliers),sum(weekday_power)/nullif(sum(weekday_n),0)
                                          /nullif(sum(weekend_power)/nullif(sum(weekend_n),0),0)
        FROM reading_validation
    """).fetchone()
    missing = expected - readings
    name, count, retired = con.execute("""
        SELECT site.name, count(*), count(*) FILTER (WHERE device.status = 'retired')
        FROM reading JOIN device USING (device_id) JOIN site USING (site_id)
        GROUP BY site.site_id, site.name ORDER BY count(*) DESC, site.site_id LIMIT 1
    """).fetchone()
    alert_counts = dict(con.execute("SELECT alert_type, count(*) FROM alert GROUP BY alert_type ORDER BY alert_type").fetchall())
    return {
        "calendar_start": start.isoformat(), "calendar_end": (END_EXCLUSIVE - timedelta(days=1)).isoformat(),
        "sampling": {
            "expected_operating_slots": expected, "missing_readings": missing,
            "missing_percent": round(100 * missing / expected, 4),
            "outliers": outliers, "outlier_percent": round(100 * outliers / readings, 4),
            "plant_power_weekday_weekend_ratio": ratio,
        },
        "site_sensor": con.execute("""
            SELECT site_type,sensor_type,count(*) FROM device JOIN site USING(site_id)
            JOIN device_model USING(model_id) GROUP BY ALL ORDER BY ALL
        """).fetchall(),
        "devices_per_site": con.execute("""
            SELECT min(n),median(n),max(n) FROM (
                SELECT count(device_id) AS n FROM site LEFT JOIN device USING(site_id) GROUP BY site_id
            )
        """).fetchone(),
        "observed_episodes": con.execute("SELECT count(*) FROM observed_episode").fetchone()[0],
        "observed_long_gaps": con.execute("SELECT count(*) FROM reading_gap").fetchone()[0],
        "alert_counts": alert_counts,
        "example_join": {
            "description": "Reading joined to device and site; site with the most readings",
            "site": name, "readings": count, "from_retired_devices": retired,
        },
    }


def main():
    ap = parser(__doc__)
    ap.add_argument("--sites", type=positive_int, default=20)
    ap.add_argument("--devices", type=positive_int, help="Device count (default 1000 small, 76500 large)")
    ap.add_argument("--days", type=positive_int, default=60)
    ap.add_argument("--interval-seconds", type=positive_int, default=300)
    args = ap.parse_args()
    if args.devices is None:
        args.devices = 76500 if args.size == "large" else 1000
    if args.days >= END_EXCLUSIVE.toordinal():
        ap.error("calendar starts before year 1")
    if args.interval_seconds > 21600:
        ap.error("interval must allow an anomaly of six hours or less")
    generate(args, dataset="iot", title="Manufacturing and IoT (synthetic)", build=build,
             keys=KEYS, relationships=RELATIONSHIPS, rules=RULES)


if __name__ == "__main__":
    main()
