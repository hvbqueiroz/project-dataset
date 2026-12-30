-- Q01 | Alert volume by site and severity | joins: 2 | pattern: business report
SELECT s.site_id, s.name, a.severity, COUNT(*) AS alerts
FROM iot.alert a JOIN iot.device d ON d.device_id = a.device_id
JOIN iot.site s ON s.site_id = d.site_id
GROUP BY s.site_id, s.name, a.severity ORDER BY s.site_id, a.severity;

-- Q02 | Outlier alert readings by plant, model and firmware status | joins: 4 | pattern: multi-table join
SELECT s.site_id, m.model_id, m.manufacturer,
       CASE WHEN d.firmware_version = m.firmware_latest THEN 'current' ELSE 'outdated' END AS firmware_status,
       COUNT(*) AS alerts, MIN(r.value) AS minimum_value, MAX(r.value) AS maximum_value
FROM iot.alert a JOIN iot.reading r ON r.device_id = a.device_id AND r.reading_ts = a.reading_ts
JOIN iot.device d ON d.device_id = r.device_id JOIN iot.site s ON s.site_id = d.site_id
JOIN iot.device_model m ON m.model_id = d.model_id
WHERE a.alert_type IN ('high', 'low') AND a.reading_ts >= CAST('2026-12-25' AS DATE)
GROUP BY s.site_id, m.model_id, m.manufacturer,
         CASE WHEN d.firmware_version = m.firmware_latest THEN 'current' ELSE 'outdated' END
ORDER BY s.site_id, m.model_id, firmware_status;

-- Q03 | Devices with the most critical alerts | joins: 0 | pattern: top-N
SELECT device_id, COUNT(*) AS critical_alerts, COUNT(resolved_ts) AS resolved
FROM iot.alert WHERE severity = 'critical'
GROUP BY device_id ORDER BY critical_alerts DESC, device_id
LIMIT 12;

-- Q04 | Daily offline incident minutes for resolved alerts | joins: 0 | pattern: time series
SELECT CAST(reading_ts AS DATE) AS alert_day, COUNT(*) AS offline_alerts,
       COUNT(resolved_ts) AS resolved,
       SUM(CAST(date_diff('minute', reading_ts, resolved_ts) AS BIGINT)) AS resolved_minutes
FROM iot.alert WHERE alert_type = 'offline'
GROUP BY CAST(reading_ts AS DATE) ORDER BY alert_day;

-- Q05 | Running maintenance spending by site | joins: 1 | pattern: window
WITH monthly AS (
    SELECT d.site_id, YEAR(m.performed_date) * 100 + MONTH(m.performed_date) AS month_key, SUM(m.cost) AS spending
    FROM iot.maintenance m JOIN iot.device d ON d.device_id = m.device_id
    GROUP BY d.site_id, YEAR(m.performed_date), MONTH(m.performed_date)
)
SELECT site_id, month_key, spending,
       SUM(spending) OVER (PARTITION BY site_id ORDER BY month_key ROWS UNBOUNDED PRECEDING) AS running_spending
FROM monthly ORDER BY site_id, month_key;

-- Q06 | Latest measurements for device 42 | joins: 0 | pattern: selective lookup
SELECT reading_ts, value, quality, battery_pct
FROM iot.reading WHERE device_id = 42 ORDER BY reading_ts DESC
LIMIT 25;

-- Q07 | Mean resolution minutes by device model and alert type | joins: 2 | pattern: service analysis
SELECT m.model_id, m.model_name, a.alert_type, COUNT(*) AS resolved,
       CAST(AVG(CAST(date_diff('minute', a.reading_ts, a.resolved_ts) AS DECIMAL(18,4))) AS DECIMAL(18,2)) AS mean_minutes
FROM iot.alert a JOIN iot.device d ON d.device_id = a.device_id
JOIN iot.device_model m ON m.model_id = d.model_id
WHERE a.resolved_ts IS NOT NULL
GROUP BY m.model_id, m.model_name, a.alert_type ORDER BY m.model_id, a.alert_type;

-- Q08 | Weak telemetry signals by firmware and production-line tag | joins: 0 | pattern: JSON
WITH telemetry AS (
    SELECT CAST(json_extract_string(r.payload, '$.rssi') AS INTEGER) AS rssi, json_extract_string(r.payload, '$.fw') AS firmware, json_extract_string(r.payload, '$.tags[0]') AS line_tag
    FROM iot.reading r
    
    WHERE r.reading_ts >= CAST('2026-12-29' AS DATE)
)
SELECT firmware, line_tag, COUNT(*) AS readings, MIN(rssi) AS weakest_rssi,
       SUM(CASE WHEN rssi <= -85 THEN 1 ELSE 0 END) AS weak_readings
FROM telemetry GROUP BY firmware, line_tag ORDER BY firmware, line_tag;
