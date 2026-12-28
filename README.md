# Project Dataset

Related, multi-table datasets (whole databases, not single files) in **CSV, Parquet, JSON and Delta**, hosted on public Azure Blob Storage so you can query them from SQL with no download and no credential.

**Website:** https://hvbqueiroz.github.io/project-dataset/

| Dataset | Tables | Path |
|---|---|---|
| TPC-H, scale factor 0.1 | 8 | `tpch/sf0.1/<format>/<table>/` |
| Contoso, 1M orders | 8 | `contoso/1m/<format>/<table>/` |
| Wide World Importers (Microsoft sample) | 31 | `wwi/base/<format>/<table>/` |
| Finance and trading (synthetic) | 6 | `finance/small/<format>/<table>/` |
| Manufacturing IoT (synthetic) | 6 | `iot/small/<format>/<table>/` |

Storage: `https://projectdataset.blob.core.windows.net/datasets` (anonymous read and list).

## Quick start (SQL Server 2025 or Azure SQL Database)

```sql
CREATE EXTERNAL DATA SOURCE ProjectDataset
WITH (LOCATION = 'abs://datasets@projectdataset.blob.core.windows.net');

SELECT TOP (10) *
FROM OPENROWSET(
    BULK 'tpch/sf0.1/parquet/nation/*.parquet',
    DATA_SOURCE = 'ProjectDataset',
    FORMAT = 'PARQUET') AS r;
```

On SQL Server 2025, first enable PolyBase with `EXEC sp_configure 'polybase enabled', 1; RECONFIGURE;`. The full, tested scripts are in [`sql/polybase/`](sql/polybase/).

## Repository

| Folder | Contents |
|---|---|
| `site/` | The website (static HTML and JavaScript, published by GitHub Actions) |
| `sql/polybase/` | Tested PolyBase scripts and their outputs |
| `generator/` | Python scripts that generate the datasets |

## Notes
- **Tested:** Parquet, Delta, CSV and JSON on SQL Server 2025 and Azure SQL Database through Azure Blob Storage. Details on the website's "What works where" page.
- **Iceberg** copies are generated but not published yet; PolyBase doesn't read Iceberg.
- **TPC-H** data is generated with DuckDB's TPC-H extension. TPC-H is a trademark of the Transaction Processing Performance Council; this is not a TPC benchmark result.
- **Wide World Importers** is Microsoft's SQL Server sample (MIT), exported table by table; geography columns are WKT text.
- **Contoso** comes from SQLBI's [Contoso Data Generator V2 ready-to-use data](https://github.com/sql-bi/Contoso-Data-Generator-V2-Data) (MIT), re-exported with DuckDB.