# Project Dataset website (prototype)

Static site, no build step or server. Open `index.html` in a browser.

| File | Purpose |
|---|---|
| `index.html` | Catalog, quick start |
| `dataset.html?id=tpch` / `?id=contoso` | Tables, column types, relationships, files, and copy-and-paste SQL |
| `compatibility.html` | What works where (from the Step 2 PolyBase tests) |
| `data/datasets.js` | Generated data. Don't edit by hand |
| `tools/build-data.ps1` | Regenerates `data/datasets.js` from the public Blob listing (file sizes) and `sql/polybase/results/02-azuresql.out` (column types inferred by PolyBase). Dataset descriptions, row counts and relationships are in the script. |

## SQL snippet status
- **Tested on both platforms** (labels on the page): data source setup, Parquet and Delta `OPENROWSET`, views over Parquet, and the staged 8-table joins. The views use schema names (`tpch.lineitem`) instead of the test script's `pd.tpch_lineitem`; the SQL is otherwise the same.
- **Not tested yet:** typed CSV (`WITH` column list) and typed JSON (`OPENJSON ... WITH`). The Step 2 tests read every CSV and JSON file as whole lines only.

## Not decided yet
Hosting (GitHub Pages needs a GitHub repo), domain name, and whether Iceberg copies get published.