# PolyBase test scripts

Run in this order against **each** platform: SQL Server 2025 and Azure SQL Database. They're the same files for both.

| Script | What it does | Reads |
|---|---|---|
| `01-format-coverage.sql` | Creates schema `pd` and two anonymous data sources (`pd_abs`, `pd_adls`). Tests every table in CSV, Parquet, JSON and Delta through **Blob (`pd_abs`) by default**: row count vs. the manifest, plus 5 full rows. Prints the PASS / WARN / FAIL matrix. `pd_adls` is created but only tested if added to `@only_sources`. | about 2.3 GB (Blob only) |
| `02-database-views.sql` | One view per table over Parquet (`pd.tpch_lineitem`, `pd.contoso_sales`, …), inferred types, row counts, and joins across all 8 tables of each dataset, compared with the DuckDB results. | about 0.2 GB |
| `99-cleanup.sql` | Drops everything the scripts created. | — |

## Requirements
- **SQL Server 2025:** sysadmin for the first run (the script enables `polybase enabled`; no restart needed). Run in a test database, not `master`.
- **Azure SQL Database:** any database; no extra setup. Data virtualization is in preview there.
- No credential, master key or SAS token: the container is public.

## Run
- **SSMS / VS Code:** open the file and execute. `01` prints progress messages as it goes.
- **sqlcmd:** `sqlcmd -S <server> -d <database> -i 01-format-coverage.sql -f 65001` (add `-G` for Microsoft Entra on Azure SQL Database).
- **Go sqlcmd with Azure CLI sign-in:** `sqlcmd -S <server> -d <database> --authentication-method ActiveDirectoryDefault -i 01-format-coverage.sql`. Omit `-f` in this client; the scripts are UTF-8. Azure SQL must allow the client's public egress IP and the signed-in identity must have database permissions.

To run a subset, edit `@only_sources`, `@only_formats` and `@only_datasets` at the top of section 3 in `01`.

In `02`, both datasets' joins read the required Parquet view columns into session-local temp tables before joining. This avoids the slow direct eight-view PolyBase plans observed on SQL Server Express. The type and row-count checks still query the views directly. Allow tempdb space for one dataset's projected data at a time; the script drops each set of temp tables after use.

## Expected results (before testing)
- **Parquet, CSV, JSON:** PASS everywhere.
- **Delta:** TPC-H tables are baseline Delta (reader 1 / writer 2). Contoso tables with timestamp columns use `timestampNtz` (reader 3 / writer 7); `product` and `orderrows` have no timestamps and stay baseline. Azure SQL Database documents Delta 1.0 only, so Contoso Delta may fail there. That's the most interesting cell.
- **`pd_adls`:** anonymous HTTP reads already work on the `.dfs` endpoint; whether PolyBase's `adls://` connector accepts anonymous access is the open question (A2).

## Actual results (2026-12-27)
| Platform | `abs://` (Blob) | `adls://` (ADLS Gen2) | `02` views and joins |
|---|---|---|---|
| SQL Server 2025 Express 17.0.1165.4 | 64/64 PASS | 64/64 PASS | All PASS (with temp-table staging) |
| Azure SQL Database 12.0.2000.8 | 64/64 PASS | **0/64** for an Entra user without a storage role (error 4860); **64/64** with Storage Blob Data Reader (no credential needed: Entra pass-through) | All PASS |

Contoso Delta (`timestampNtz`) passed on both platforms through `abs://`. Outputs are in `results\`; details on the website's [What works where](https://hvbqueiroz.github.io/project-dataset/compatibility.html) page.

## 03-wwi-varchar-max.sql
Text values over 8,000 bytes fail with error 16507 when PolyBase infers `varchar(8000)`. Declaring the column as `varchar(max)` in a `WITH` clause fixes it: tested 2026-12-28 on SQL Server 2025 and Azure SQL Database, Parquet and Delta, with full values returned (WWI country borders, up to 448,816 bytes). Outputs: `results\03-*-wwi-varchar.out`.
