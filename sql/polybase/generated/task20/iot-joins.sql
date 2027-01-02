-- Stage only the columns needed for this example.
SELECT device_id, reading_ts INTO #reading FROM iot.reading;
SELECT device_id, reading_ts INTO #alert FROM iot.alert;
SELECT device_id, site_id, model_id INTO #device FROM iot.device;
SELECT site_id, name INTO #site FROM iot.site;
SELECT model_id, model_name INTO #device_model FROM iot.device_model;
SELECT device_id INTO #maintenance FROM iot.maintenance;
-- Join check: expect 10,157 rows. Maintenance is optional and deduplicated by device.
SELECT COUNT_BIG(*) AS joined_rows
FROM #alert a
JOIN #reading r ON r.device_id = a.device_id AND r.reading_ts = a.reading_ts
JOIN #device d ON d.device_id = r.device_id
JOIN #site s ON s.site_id = d.site_id
JOIN #device_model m ON m.model_id = d.model_id
LEFT JOIN (SELECT DISTINCT device_id FROM #maintenance) mt ON mt.device_id = d.device_id;
-- Linked alerts per 1,000 readings by site and model (aggregate per device first)
WITH reading_counts AS (
    SELECT device_id, COUNT_BIG(*) AS n FROM #reading GROUP BY device_id
), alert_counts AS (
    SELECT a.device_id, COUNT_BIG(*) AS n FROM #alert a
    WHERE EXISTS (SELECT 1 FROM #reading r WHERE r.device_id = a.device_id
                  AND r.reading_ts = a.reading_ts)
    GROUP BY a.device_id
)
SELECT s.name AS site, m.model_name, SUM(r.n) AS readings,
       SUM(COALESCE(a.n, 0)) AS linked_alerts,
       CAST(SUM(COALESCE(a.n, 0)) * 1000.000000 / SUM(r.n) AS decimal(18,4)) AS alerts_per_1000
FROM reading_counts r JOIN #device d ON d.device_id = r.device_id
JOIN #site s ON s.site_id = d.site_id
JOIN #device_model m ON m.model_id = d.model_id
LEFT JOIN alert_counts a ON a.device_id = d.device_id
GROUP BY s.name, m.model_name ORDER BY s.name, m.model_name;
