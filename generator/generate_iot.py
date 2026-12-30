"""Generate synthetic manufacturing and IoT data in the five Project Dataset formats."""

from __future__ import annotations

from datetime import date, timedelta
from math import sqrt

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
        SELECT i::INTEGER AS site_id, printf('Project site %04d', i) AS name,
               country, city, latitude::DECIMAL(9,4) AS latitude, longitude::DECIMAL(9,4) AS longitude,
               timezone, (['plant','warehouse','cold storage'])[1 + (i - 1) % 3] AS site_type
        FROM range(1, ?) r(i) JOIN cities c ON (i - 1) % 20 = c.city_id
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
        CREATE TEMP TABLE device_window AS
        SELECT i::INTEGER AS device_id, (1 + (i - 1) % ?)::INTEGER AS site_id,
               (1 + (i - 1) % 15)::INTEGER AS model_id,
               CASE WHEN ? > 1 AND random() < 0.05 THEN
                   least(? - 1, greatest(1, floor(? * (0.25 + 0.65 * random()))::BIGINT))
                   ELSE ? END AS active_slots
        FROM range(1, ?) r(i)
    """, [args.sites, slots, slots, slots, slots, args.devices + 1])
    con.execute("""
        CREATE TABLE device AS
        SELECT device_id, printf('PD-IOT-%07d', device_id) AS serial, site_id, model_id,
               ?::DATE - (1 + floor(random() * 1460)::INTEGER) AS installed_date,
               CASE WHEN random() < 0.8 THEN firmware_latest ELSE '1.9.9' END AS firmware_version,
               CASE WHEN active_slots = ? THEN 'active' ELSE 'retired' END AS status,
               CASE WHEN active_slots < ?
                    THEN make_timestamp(epoch_us(?::TIMESTAMP) + active_slots * ?) END AS retired_at
        FROM device_window JOIN device_model USING (model_id) ORDER BY device_id
    """, [start, slots, slots, start, step_us])


def build_readings(con, args, start, slots, step_us):
    large = args.size == "large"
    batch_size = max(1, KEY_BATCH_ROWS // slots) if large else args.devices
    filter_devices = "WHERE device_id >= ? AND device_id < ?" if large else ""
    readings = f"""
        WITH model_range AS MATERIALIZED (
            SELECT device_id, active_slots, site_id, firmware_version,
                   normal_min::DOUBLE AS lo, normal_max::DOUBLE AS hi
            FROM device JOIN device_window USING (device_id, site_id, model_id)
            JOIN device_model USING (model_id)
            {filter_devices}
        ), samples AS MATERIALIZED (
            SELECT device_id, site_id, firmware_version, lo, hi, slot,
                   random() AS band, random() AS noise, random() AS quality_sample,
                   -42 - floor(54 * random())::INTEGER AS rssi,
                   greatest(0, least(100, round(100 - 70 * slot / ? + 6 * (random() - 0.5))))::INTEGER AS battery_pct
            FROM model_range CROSS JOIN range(?) r(slot)
            WHERE slot < active_slots AND (slot = 0 OR hash(device_id, slot, ?::BIGINT) % 10000 >= 100)
        )
        SELECT device_id, make_timestamp(epoch_us(?::TIMESTAMP) + slot * ?) AS reading_ts,
               (CASE WHEN band < 0.0025 THEN lo - (hi - lo) * (0.08 + 0.16 * noise)
                     WHEN band < 0.005 THEN hi + (hi - lo) * (0.08 + 0.16 * noise)
                     ELSE (lo + hi) / 2 + (hi - lo) * (
                          0.28 * sin(2 * pi() * ((slot * ?) % 86400) / 86400.0 + 0.31 * site_id)
                          + 0.26 * (noise - 0.5))
                END)::DECIMAL(18,4) AS value,
               CASE WHEN band < 0.005 THEN 'bad'
                    WHEN quality_sample < 0.015 THEN 'suspect' ELSE 'good' END AS quality,
               battery_pct, printf('{{"rssi":%d,"fw":"%s","tags":["line-%d"]}}',
                                    rssi, firmware_version, 1 + (device_id - 1) % 8) AS payload
        FROM samples ORDER BY device_id, reading_ts
    """
    gaps = f"""
        WITH following AS (
            SELECT device_id, reading_ts,
                   lead(reading_ts) OVER (PARTITION BY device_id ORDER BY reading_ts) AS next_reading
            FROM reading
            {filter_devices}
        )
        SELECT device_id, reading_ts FROM following
        WHERE date_diff('second', reading_ts, next_reading) > ?
    """
    for batch, first in enumerate(range(1, args.devices + 1, batch_size)):
        upper = min(first + batch_size, args.devices + 1)
        bounds = [first, upper] if large else []
        readings_target = "INSERT INTO reading" if batch else "CREATE TABLE reading AS"
        gaps_target = "INSERT INTO reading_gap" if batch else "CREATE TEMP TABLE reading_gap AS"
        con.execute(f"{readings_target} {readings}",
                    [*bounds, slots, slots, args.seed, start, step_us, args.interval_seconds])
        con.execute(f"{gaps_target} {gaps}", [*bounds, args.interval_seconds])
        if large and (batch % 20 == 19 or upper > args.devices):
            print(f"iot: generated readings and located gaps for {upper - 1:,}/{args.devices:,} devices.", flush=True)


def build_events(con, start, step_us):
    con.execute("""
        CREATE TABLE alert AS
        WITH events AS MATERIALIZED (
            SELECT device_id, reading_ts,
                   CASE WHEN value > normal_max THEN 'high' ELSE 'low' END AS alert_type
            FROM reading JOIN device USING (device_id) JOIN device_model USING (model_id)
            WHERE value < normal_min OR value > normal_max
            UNION ALL
            SELECT device_id, reading_ts, 'offline' FROM reading_gap WHERE random() < 0.02
        ), responses AS MATERIALIZED (
            SELECT *,
                   CASE WHEN alert_type = 'offline' THEN 'info'
                        WHEN random() < 0.2 THEN 'critical' ELSE 'warning' END AS severity,
                   CASE WHEN random() < 0.86 THEN reading_ts +
                       (1 + floor(random() * 120)::INTEGER) * INTERVAL 1 MINUTE END AS acknowledged_ts
            FROM events
        )
        SELECT row_number() OVER (ORDER BY device_id, reading_ts, alert_type) AS alert_id,
               device_id, reading_ts, alert_type, severity, acknowledged_ts,
               CASE WHEN acknowledged_ts IS NOT NULL AND random() < 0.79 THEN acknowledged_ts +
                   (1 + floor(random() * 1440)::INTEGER) * INTERVAL 1 MINUTE END AS resolved_ts
        FROM responses ORDER BY alert_id
    """)
    con.execute("""
        CREATE TABLE maintenance AS
        WITH events AS MATERIALIZED (
            SELECT device_id, event,
                   make_timestamp(epoch_us(?::TIMESTAMP) +
                       floor(random() * active_slots)::BIGINT * ?)::DATE AS performed_date,
                   (['calibration','repair','replacement','firmware'])[1 + floor(random() * 4)::INTEGER] AS kind
            FROM device_window CROSS JOIN range(3) r(event)
            WHERE random() < 0.64
        )
        SELECT ((device_id::BIGINT - 1) * 3 + event + 1)::BIGINT AS maintenance_id, device_id,
               performed_date, kind, printf('TECH-%03d', 1 + floor(random() * 48)::INTEGER) AS technician,
               (CASE kind WHEN 'firmware' THEN 30 WHEN 'calibration' THEN 65
                     WHEN 'repair' THEN 180 ELSE 440 END * (0.75 + 0.5 * random()))::DECIMAL(18,4) AS cost
        FROM events ORDER BY maintenance_id
    """, [start, step_us])


def check_rate(observed, opportunities, rate, name):
    mean = opportunities * rate
    tolerance = max(1, 6 * sqrt(mean * (1 - rate)))
    if abs(observed - mean) > tolerance:
        raise ValueError(f"{name}: {observed} of {opportunities}, outside tolerance for {rate:.1%}")


def build(con, args):
    start = END_EXCLUSIVE - timedelta(days=args.days)
    slots = (args.days * 86400 + args.interval_seconds - 1) // args.interval_seconds
    step_us = args.interval_seconds * 1_000_000
    build_dimensions(con, args, start, slots, step_us)
    build_readings(con, args, start, slots, step_us)
    build_events(con, start, step_us)
    expected = con.execute("SELECT sum(active_slots) FROM device_window").fetchone()[0]
    readings, outliers = con.execute("""
        SELECT count(*), count(*) FILTER (WHERE value < normal_min OR value > normal_max)
        FROM reading JOIN device USING (device_id) JOIN device_model USING (model_id)
    """).fetchone()
    missing = expected - readings
    check_rate(missing, expected - args.devices, 0.01, "missing slots")
    check_rate(outliers, readings, 0.005, "out-of-range readings")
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
            "rate_checks": "passed",
        },
        "alert_counts": alert_counts,
        "example_join": {
            "description": "Reading joined to device and site; site with the most readings",
            "site": name, "readings": count, "from_retired_devices": retired,
        },
    }


def main():
    ap = parser(__doc__)
    ap.add_argument("--sites", type=positive_int, default=20)
    ap.add_argument("--devices", type=positive_int, default=1000)
    ap.add_argument("--days", type=positive_int, default=60)
    ap.add_argument("--interval-seconds", type=positive_int, default=300)
    args = ap.parse_args()
    if args.days >= END_EXCLUSIVE.toordinal():
        ap.error("calendar starts before year 1")
    generate(args, dataset="iot", title="Manufacturing and IoT (synthetic)", build=build,
             keys=KEYS, relationships=RELATIONSHIPS, rules=RULES)


if __name__ == "__main__":
    main()
