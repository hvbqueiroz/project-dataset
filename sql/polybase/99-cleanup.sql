/* Project Dataset - remove everything the PolyBase test scripts created.
   Doesn't change PolyBase configuration on SQL Server. */
SET NOCOUNT ON;
DECLARE @sql nvarchar(max) = N'';
SELECT @sql += N'DROP VIEW pd.' + QUOTENAME(name) + N';' + CHAR(10)
FROM sys.views WHERE schema_id = SCHEMA_ID('pd');
EXEC (@sql);
DROP TABLE IF EXISTS pd.test_results;
DROP TABLE IF EXISTS pd.expected_rows;
IF EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = 'pd_abs')  DROP EXTERNAL DATA SOURCE pd_abs;
IF EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = 'pd_adls') DROP EXTERNAL DATA SOURCE pd_adls;
IF SCHEMA_ID('pd') IS NOT NULL EXEC (N'DROP SCHEMA pd');
GO
