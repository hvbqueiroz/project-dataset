/* Project Dataset - clean up the PolyBase test objects, not arbitrary objects in pd.
   Doesn't change PolyBase configuration on SQL Server. */
SET NOCOUNT ON;
DECLARE @sql nvarchar(max) = N'';
IF OBJECT_ID(N'pd.expected_rows', N'U') IS NOT NULL
BEGIN
    -- Require the manifest row and the definition emitted by 02-database-views.sql.
    SELECT @sql += N'DROP VIEW pd.' + QUOTENAME(v.name) + N';' + CHAR(10)
    FROM sys.views AS v
    JOIN pd.expected_rows AS e ON v.name = CONCAT(e.dataset, '_', e.table_name)
    JOIN sys.sql_modules AS m ON m.object_id = v.object_id
    CROSS APPLY (VALUES (CONCAT(
        N'VIEW pd.', QUOTENAME(v.name), N' AS', CHAR(10),
        N'SELECT * FROM OPENROWSET(', CHAR(10),
        N'    BULK ''', e.dataset, '/', e.size, '/parquet/', e.table_name, '/*.parquet'',', CHAR(10),
        N'    DATA_SOURCE = ''pd_abs'',', CHAR(10),
        N'    FORMAT = ''PARQUET'') AS r;'
    ))) AS body(definition)
    WHERE v.schema_id = SCHEMA_ID(N'pd')
      AND EXISTS (
          SELECT 1
          FROM (VALUES (N'CREATE OR ALTER '), (N'CREATE   '), (N'CREATE '), (N'ALTER ')) AS verb(prefix)
          WHERE m.definition COLLATE Latin1_General_100_BIN2 = CONCAT(verb.prefix, body.definition)
            AND DATALENGTH(m.definition) = DATALENGTH(CONCAT(verb.prefix, body.definition))
      )
      AND NOT EXISTS (
          SELECT 1 FROM sys.sql_expression_dependencies AS d
          WHERE d.referenced_id = v.object_id AND d.referencing_id <> v.object_id
      );
END;
EXEC (@sql);

IF NOT EXISTS (
    SELECT 1 FROM sys.objects
    WHERE schema_id = SCHEMA_ID(N'pd') AND parent_object_id = 0
      AND object_id NOT IN (ISNULL(OBJECT_ID(N'pd.expected_rows', N'U'), 0),
                            ISNULL(OBJECT_ID(N'pd.test_results', N'U'), 0))
)
AND NOT EXISTS (
    SELECT 1 FROM sys.sql_expression_dependencies
    WHERE referenced_id IN (OBJECT_ID(N'pd.expected_rows', N'U'), OBJECT_ID(N'pd.test_results', N'U'))
)
AND NOT EXISTS (
    SELECT 1 FROM sys.foreign_keys
    WHERE referenced_object_id IN (OBJECT_ID(N'pd.expected_rows', N'U'), OBJECT_ID(N'pd.test_results', N'U'))
)
BEGIN
    DROP TABLE IF EXISTS pd.test_results;
    DROP TABLE IF EXISTS pd.expected_rows;
END;

SET @sql = N'';
SELECT @sql += N'DROP EXTERNAL DATA SOURCE ' + QUOTENAME(s.name) + N';' + CHAR(10)
FROM sys.external_data_sources AS s
WHERE s.credential_id = 0
  AND ((s.name = N'pd_abs' AND s.location = N'abs://datasets@projectdataset.blob.core.windows.net')
    OR (s.name = N'pd_adls' AND s.location = N'adls://datasets@projectdataset.dfs.core.windows.net'))
  AND NOT EXISTS (SELECT 1 FROM sys.external_tables AS t WHERE t.data_source_id = s.data_source_id)
  AND NOT EXISTS (
      SELECT 1 FROM sys.sql_modules AS m
      WHERE CHARINDEX(s.name COLLATE Latin1_General_100_CI_AS, m.definition COLLATE Latin1_General_100_CI_AS) > 0
  );
EXEC (@sql);

IF SCHEMA_ID(N'pd') IS NOT NULL
AND NOT EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(N'pd'))
AND NOT EXISTS (SELECT 1 FROM sys.types WHERE schema_id = SCHEMA_ID(N'pd'))
AND NOT EXISTS (SELECT 1 FROM sys.xml_schema_collections WHERE schema_id = SCHEMA_ID(N'pd'))
    EXEC (N'DROP SCHEMA pd');
GO
