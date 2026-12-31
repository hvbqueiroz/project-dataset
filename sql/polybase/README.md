# PolyBase test scripts

Run in this order against **each** platform: SQL Server 2025 and Azure SQL Database. They're the same files for both.

| Script | What it does | Reads |
|---|---|---|
| `01-format-coverage.sql` | Creates schema `pd` and two anonymous data sources (`pd_abs`, `pd_adls`). Tests every table in CSV, Parquet, JSON and Delta through **Blob (`pd_abs`) by default**: row count vs. the manifest, plus 5 full rows. Prints the PASS / WARN / FAIL matrix. `pd_adls` is created but only tested if added to `@only_sources`. | about 2.3 GB (Blob only) |
| `02-database-views.sql` | One view per table over Parquet (`pd.tpch_lineitem`, `pd.contoso_sales`, …), inferred types, row counts, and joins across all 8 tables of each dataset, compared with the DuckDB results. | about 0.2 GB |
| `99-cleanup.sql` | Drops views whose names and definitions match `02`, retaining unrelated or referenced views and shared objects still in use. | — |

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

Contoso Delta (`timestampNtz`) passed on both platforms through `abs://`. Outputs are in `results\`; details in `docs\02d-polybase-results.md`.

## Website, typed fidelity, and workload suite

From the project root on the owner's server, with Node.js available and the local Parquet copies in `data\`:

```powershell
.\.venv\Scripts\python.exe -B .\sql\polybase\harness\run_suite.py --platform sqlserver --datasets tpch,contoso,wwi --suites snippets,typed,workloads --timeout-seconds 600
```

`--prepare-only` validates the inputs and saves the exact website SQL to `generated\` without connecting. The two setup blocks in each generated file are alternatives, not successive steps. Run SQL Server first, with PolyBase already enabled. Both targets must already have the anonymous `pd_abs` source. The website snippets use `ProjectDataset` at the same Blob location; the harness creates and removes that alias if needed. View samples use separate transactions because a bulk-read failure can roll back the transaction. Existing schemas and view definitions are retained; an exact `CREATE SCHEMA` against an existing schema is recorded separately from view creation and reads. The harness does not run `99-cleanup.sql`.

For `--platform azuresql`, use the approved Entra account through Azure CLI on `PATH`. Firewall approvals, Azure SQL free-offer budget checks, and removal of the temporary rule are separate operator steps. The harness does not change firewall, storage or database settings.

Snippet and fingerprint CSVs go to `results\`; workload CSVs go to `sql\workloads\results\`. Partial runs are visible as `.csv.partial` files; the final CSV replaces the prior result only when its suite finishes. Keep the terminal open for the run and its ten-minute watchdog. Typed results distinguish explicit, inferred and alternate tests, retain original conversion errors, and show both values for each completed comparison. Workloads retain the direct outcome even when projecting data into session-local tables restores exact DuckDB parity.
