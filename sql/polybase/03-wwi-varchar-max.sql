-- Task 09: compare inferred and explicitly typed WWI Border reads on Blob.
SET NOCOUNT ON;
SET ANSI_WARNINGS ON;

IF DB_NAME() NOT IN (N'ProjectDatasetPolyBaseTest', N'freedb01')
    THROW 50000, 'Run this test only in the Project Dataset test databases.', 1;

IF NOT EXISTS (SELECT 1 FROM sys.external_data_sources WHERE name = N'pd_abs')
    EXEC (N'CREATE EXTERNAL DATA SOURCE pd_abs
            WITH (LOCATION = ''abs://datasets@projectdataset.blob.core.windows.net'')');

IF NOT EXISTS (
    SELECT 1 FROM sys.external_data_sources
    WHERE name = N'pd_abs'
      AND location = N'abs://datasets@projectdataset.blob.core.windows.net'
      AND ISNULL(credential_id, 0) = 0
)
    THROW 50001, 'pd_abs does not point to the expected anonymous Blob container.', 1;

SELECT DB_NAME() AS target, CONVERT(varchar(32), SERVERPROPERTY('ProductVersion')) AS build,
       CONVERT(int, SERVERPROPERTY('EngineEdition')) AS engine_edition;

DECLARE @targets TABLE (
    table_name sysname, id_column sysname, name_column sysname, name_length int,
    expected_n int, expected_wkt_bytes bigint
);
INSERT @targets VALUES
    (N'application_countries', N'CountryID', N'CountryName', 60, 190, 448816),
    (N'application_stateprovinces', N'StateProvinceID', N'StateProvinceName', 50, 53, 62903);

DECLARE @results TABLE (
    table_name sysname, sequence int, case_id varchar(12), file_format varchar(7),
    border_type varchar(16), n int, max_bytes bigint, expected_n int,
    expected_max_bytes bigint, status varchar(4), elapsed_ms bigint,
    error_number int, error_message nvarchar(4000)
);

DECLARE @table sysname, @id sysname, @name sysname, @name_length int,
        @expected_n int, @expected_wkt_bytes bigint, @sequence int, @case varchar(12),
        @format varchar(7), @border_type varchar(16), @fallback_for varchar(12),
        @sql nvarchar(max), @n int, @max_bytes bigint, @expected_max_bytes bigint,
        @started datetime2(7), @error_number int, @error_message nvarchar(4000),
        @status varchar(4);

DECLARE cases CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.table_name, t.id_column, t.name_column, t.name_length, t.expected_n,
           t.expected_wkt_bytes, c.sequence, c.case_id, c.file_format, c.border_type, c.fallback_for
    FROM @targets AS t
    CROSS JOIN (VALUES
        (1, 'A',          'PARQUET', '',              ''),
        (2, 'B',          'PARQUET', 'varchar(max)',  ''),
        (3, 'B fallback', 'PARQUET', 'nvarchar(max)', 'B'),
        (4, 'C',          'DELTA',   'varchar(max)',  ''),
        (5, 'C fallback', 'DELTA',   'nvarchar(max)', 'C'),
        (6, 'D',          'PARQUET', '',              '')
    ) AS c(sequence, case_id, file_format, border_type, fallback_for)
    ORDER BY t.table_name, c.sequence;

OPEN cases;
FETCH NEXT FROM cases INTO @table, @id, @name, @name_length, @expected_n,
    @expected_wkt_bytes, @sequence, @case, @format, @border_type, @fallback_for;
WHILE @@FETCH_STATUS = 0
BEGIN
    IF @fallback_for = '' OR EXISTS (
        SELECT 1 FROM @results
        WHERE table_name = @table AND case_id = @fallback_for AND status = 'FAIL'
    )
    BEGIN
        SET @sql = CONCAT(N'SELECT @n = COUNT(*)',
            CASE WHEN @case = 'D' THEN N'' ELSE N', @m = MAX(DATALENGTH([Border]))' END,
            N' FROM OPENROWSET(BULK ''wwi/base/', LOWER(@format), N'/', @table, N'/',
            CASE WHEN @format = 'PARQUET' THEN N'*.parquet' ELSE N'' END,
            N''', DATA_SOURCE = ''pd_abs'', FORMAT = ''', @format, N''')',
            CASE
                WHEN @case = 'D' THEN CONCAT(N' WITH (', QUOTENAME(@id), N' int, ',
                    QUOTENAME(@name), N' nvarchar(', @name_length, N'))')
                WHEN @border_type <> '' THEN CONCAT(N' WITH (', QUOTENAME(@id),
                    N' int, [Border] ', @border_type, N')')
                ELSE N''
            END, N' AS r;');

        -- WKT is ASCII, so an nvarchar value occupies twice the source byte length.
        SET @expected_max_bytes = CASE WHEN @case = 'D' THEN NULL
            WHEN @border_type = 'nvarchar(max)' THEN 2 * @expected_wkt_bytes
            ELSE @expected_wkt_bytes END;
        SELECT @n = NULL, @max_bytes = NULL, @error_number = NULL, @error_message = NULL,
               @status = 'FAIL', @started = SYSUTCDATETIME();
        BEGIN TRY
            EXEC sys.sp_executesql @sql, N'@n int OUTPUT, @m bigint OUTPUT',
                @n = @n OUTPUT, @m = @max_bytes OUTPUT;
            IF @n = @expected_n AND (@case = 'D' OR @max_bytes = @expected_max_bytes)
                SET @status = 'PASS';
            ELSE
                SET @error_message = N'Row count or maximum byte length differs from the reference.';
        END TRY
        BEGIN CATCH
            SELECT @error_number = ERROR_NUMBER(), @error_message = ERROR_MESSAGE();
        END CATCH;

        INSERT @results VALUES (@table, @sequence, @case, @format,
            CASE WHEN @case = 'A' THEN 'inferred' WHEN @case = 'D' THEN 'omitted' ELSE @border_type END,
            @n, @max_bytes, @expected_n, @expected_max_bytes, @status,
            DATEDIFF_BIG(millisecond, @started, SYSUTCDATETIME()), @error_number, @error_message);
    END;

    FETCH NEXT FROM cases INTO @table, @id, @name, @name_length, @expected_n,
        @expected_wkt_bytes, @sequence, @case, @format, @border_type, @fallback_for;
END;
CLOSE cases;
DEALLOCATE cases;

SELECT table_name, case_id, file_format, border_type, n, max_bytes, expected_n,
       expected_max_bytes, status, elapsed_ms, error_number, error_message
FROM @results
ORDER BY table_name, sequence;
