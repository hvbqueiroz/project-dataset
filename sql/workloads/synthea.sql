-- Q01 | Diagnoses by patient age at onset | joins: 1 | pattern: business report
WITH cohort AS (
    SELECT c.DESCRIPTION, DATEDIFF(year, p.BIRTHDATE, c.START) - CASE WHEN DATEADD(year, DATEDIFF(year, p.BIRTHDATE, c.START), p.BIRTHDATE) > c.START THEN 1 ELSE 0 END AS age
    FROM synthea.conditions c JOIN synthea.patients p ON p.Id = c.PATIENT
), age_groups AS (
    SELECT DESCRIPTION, CASE WHEN age < 18 THEN '<18' WHEN age < 40 THEN '18-39'
                             WHEN age < 65 THEN '40-64' ELSE '65+' END AS age_band
    FROM cohort
)
SELECT age_band, DESCRIPTION, COUNT(*) AS diagnoses
FROM age_groups GROUP BY age_band, DESCRIPTION ORDER BY age_band, diagnoses DESC, DESCRIPTION;

-- Q02 | Encounter claims by payer, provider specialty and hospital state | joins: 4 | pattern: multi-table join
SELECT o.STATE AS hospital_state, y.NAME AS payer, d.SPECIALITY AS specialty,
       COUNT(*) AS encounters, COUNT(DISTINCT p.Id) AS patients,
       SUM(e.TOTAL_CLAIM_COST) AS billed, SUM(e.PAYER_COVERAGE) AS covered
FROM synthea.encounters e JOIN synthea.payers y ON y.Id = e.PAYER
JOIN synthea.organizations o ON o.Id = e.ORGANIZATION
JOIN synthea.providers d ON d.Id = e.PROVIDER JOIN synthea.patients p ON p.Id = e.PATIENT
GROUP BY o.STATE, y.NAME, d.SPECIALITY ORDER BY hospital_state, payer, specialty;

-- Q03 | Most frequently recorded condition codes | joins: 0 | pattern: top-N
SELECT TOP (15) CODE, DESCRIPTION, COUNT(*) AS diagnoses, COUNT(DISTINCT PATIENT) AS patients
FROM synthea.conditions GROUP BY CODE, DESCRIPTION ORDER BY diagnoses DESC, CODE, DESCRIPTION;

-- Q04 | Monthly demand and cost by encounter class | joins: 0 | pattern: time series
SELECT YEAR(START) * 100 + MONTH(START) AS month_key, ENCOUNTERCLASS,
       COUNT(*) AS encounters, SUM(TOTAL_CLAIM_COST) AS billed
FROM synthea.encounters
GROUP BY YEAR(START), MONTH(START), ENCOUNTERCLASS ORDER BY month_key, ENCOUNTERCLASS;

-- Q05 | Inpatient readmissions within 30 days by month | joins: 0 | pattern: window
WITH stays AS (
    SELECT START, LAG(STOP) OVER (PARTITION BY PATIENT ORDER BY START, Id) AS previous_discharge
    FROM synthea.encounters WHERE ENCOUNTERCLASS = 'inpatient'
)
SELECT YEAR(START) * 100 + MONTH(START) AS month_key, COUNT(*) AS admissions,
       SUM(CASE WHEN START >= previous_discharge AND DATEDIFF(day, previous_discharge, START) <= 30
                THEN 1 ELSE 0 END) AS readmissions
FROM stays GROUP BY YEAR(START), MONTH(START) ORDER BY month_key;

-- Q06 | Recent encounters for one patient | joins: 0 | pattern: selective lookup
SELECT TOP (20) Id, PATIENT, START, ENCOUNTERCLASS, TOTAL_CLAIM_COST
FROM synthea.encounters WHERE PATIENT = (SELECT MIN(PATIENT) FROM synthea.encounters)
ORDER BY START DESC, Id;

-- Q07 | Outstanding claim amounts by status and service month | joins: 0 | pattern: revenue cycle
SELECT YEAR(SERVICEDATE) * 100 + MONTH(SERVICEDATE) AS month_key, STATUS1,
       COUNT(*) AS claims, SUM(COALESCE(OUTSTANDING1, 0) + COALESCE(OUTSTANDING2, 0) +
                               COALESCE(OUTSTANDINGP, 0)) AS outstanding
FROM synthea.claims GROUP BY YEAR(SERVICEDATE), MONTH(SERVICEDATE), STATUS1
ORDER BY month_key, STATUS1;

-- Q08 | FHIR patients and family names by birth decade and gender | joins: 0 | pattern: JSON
WITH patients AS (
    SELECT YEAR(CAST(JSON_VALUE(p.resource, '$.birthDate') AS DATE)) AS birth_year, JSON_VALUE(p.resource, '$.gender') AS gender, JSON_VALUE(p.resource, '$.name[0].family') AS family
    FROM OPENROWSET(BULK 'synthea/small/fhir/Patient.ndjson', DATA_SOURCE = 'pd_abs', FORMAT = 'CSV', FIELDTERMINATOR = '0x0b', FIELDQUOTE = '0x0b', ROWTERMINATOR = '0x0a') WITH (resource varchar(max) 1) AS p
)
SELECT birth_year - birth_year % 10 AS birth_decade, gender,
       COUNT(*) AS patients, COUNT(DISTINCT family) AS distinct_family_names
FROM patients GROUP BY birth_year - birth_year % 10, gender ORDER BY birth_decade, gender;
