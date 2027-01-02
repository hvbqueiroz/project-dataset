# Project Dataset website (prototype)

Static site, no build step or server. Open `index.html` in a browser.

| File | Purpose |
|---|---|
| `index.html` | Catalog, quick start |
| `dataset.html?id=<dataset>` | Tables, column types, relationships, files, and copy-and-paste SQL |
| `compatibility.html` | What works where (from the PolyBase tests) |
| `data/datasets.js` | Generated data. Don't edit by hand |
| `tools/build-data.ps1` | Regenerates `data/datasets.js` from the public Blob listing (file sizes) and `sql/polybase/results/02-azuresql.out` (column types inferred by PolyBase). Dataset descriptions, row counts and relationships are in the script. |

## SQL snippet status
Badges on the dataset pages come from the per-snippet results of the PolyBase test harness. A snippet shows **Tested on both platforms** only if that exact SQL passed on SQL Server 2025 and on Azure SQL Database. `tools/build-data.ps1` reads `sql/polybase/results/snippets-*.csv` (task 17) and then `sql/polybase/results/task19/snippets-*.csv` (task 19, 2026-12-31), which replace the older results.

As of 2026-12-31, every snippet shown on the site is tested: data source setup, `OPENROWSET` for Parquet, Delta, typed CSV and typed JSON on every table, and the views script. The staged "join all tables" example exists only for TPC-H and Contoso, and both are tested. WWI, Finance and IoT don't have a join example yet, so their joins are untested. Server task 20 writes and tests them; they're added here afterwards, using the exact SQL that was tested.

## Hosting
GitHub Pages: https://hvbqueiroz.github.io/project-dataset/