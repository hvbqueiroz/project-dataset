# Builds site\data\datasets.js from:
#   - the anonymous Blob listing of https://projectdataset.blob.core.windows.net/datasets (file sizes)
#   - sql\polybase\results\02-azuresql.out (column types inferred by PolyBase on Azure SQL Database)
#   - the dataset metadata below (descriptions, row counts from the manifests, relationships)
# Re-run after publishing new data:  powershell -File site\tools\build-data.ps1
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$account = 'projectdataset'; $container = 'datasets'
$blobBase = "https://$account.blob.core.windows.net/$container"

$meta = [ordered]@{
  tpch = [ordered]@{
    id = 'tpch'; title = 'TPC-H'; domain = 'Sales and orders (benchmark)'
    summary = 'The classic decision-support schema: customers, orders and line items, with parts, suppliers, nations and regions. Every key has a match, so joins across all 8 tables are exact.'
    source = "Generated with DuckDB's tpch extension (dbgen)."
    license = 'TPC-H data is generated under the TPC EULA. Redistribution terms are under review. Results here are not official TPC-H benchmark results.'
    licenseStatus = 'review'
    sizes = @([ordered]@{ id = 'sf0.1'; label = 'Scale factor 0.1 (about 30 MB as Parquet)' })
    rows = [ordered]@{ region = 5; nation = 25; customer = 15000; orders = 150000; lineitem = 600572; part = 20000; supplier = 1000; partsupp = 80000 }
    relationships = @(
      @('nation', 'n_regionkey', 'region', 'r_regionkey'),
      @('customer', 'c_nationkey', 'nation', 'n_nationkey'),
      @('supplier', 's_nationkey', 'nation', 'n_nationkey'),
      @('orders', 'o_custkey', 'customer', 'c_custkey'),
      @('lineitem', 'l_orderkey', 'orders', 'o_orderkey'),
      @('lineitem', 'l_partkey, l_suppkey', 'partsupp', 'ps_partkey, ps_suppkey'),
      @('partsupp', 'ps_partkey', 'part', 'p_partkey'),
      @('partsupp', 'ps_suppkey', 'supplier', 's_suppkey')
    )
    joinCheck = 'All 8 tables joined: 600,572 rows (one per line item) on SQL Server 2025 and Azure SQL Database.'
  }
  contoso = [ordered]@{
    id = 'contoso'; title = 'Contoso'; domain = 'Retail, point of sale and eCommerce'
    summary = 'A realistic retail star schema: about 1 million orders, 2.3 million sales lines, customers, products, stores, a date table and daily currency exchange rates.'
    source = "SQLBI Contoso Data Generator V2, ready-to-use data (MIT license), re-exported to five formats."
    license = 'MIT (SQLBI Contoso Data Generator V2).'
    licenseStatus = 'ok'
    sizes = @([ordered]@{ id = '1m'; label = '1M orders (about 100 MB as Parquet)' })
    rows = [ordered]@{ currencyexchange = 100450; customer = 104990; date = 4018; orderrows = 2349091; orders = 980666; product = 2517; sales = 2349091; store = 74 }
    relationships = @(
      @('orderrows', 'OrderKey', 'orders', 'OrderKey'),
      @('sales', 'OrderKey, LineNumber', 'orderrows', 'OrderKey, RowNumber'),
      @('orders', 'CustomerKey', 'customer', 'CustomerKey'),
      @('orders', 'StoreKey', 'store', 'StoreKey'),
      @('orderrows', 'ProductKey', 'product', 'ProductKey'),
      @('sales', 'CustomerKey', 'customer', 'CustomerKey'),
      @('sales', 'StoreKey', 'store', 'StoreKey'),
      @('sales', 'ProductKey', 'product', 'ProductKey'),
      @('sales', 'OrderDate', 'date', 'Date'),
      @('sales', 'OrderDate, CurrencyCode', 'currencyexchange', 'Date, FromCurrency (ToCurrency = ''USD'')')
    )
    joinCheck = 'All 8 tables joined: 2,349,091 sales lines, 1,192,822 with equal exchange rates, on SQL Server 2025 and Azure SQL Database. Note: currencyexchange.Exchange and sales.ExchangeRate are not interchangeable.'
    notes = 'Known limit (tested 2026-12-30): in CSV, empty strings read as NULL, so customer.Company, product.WeightUnit and store.Status have more NULLs in CSV than in Parquet, Delta or JSON.'
  }
  # Datasets with a `manifest` take their tables, row counts, column types and
  # relationships from the published manifest.json instead of the lists above.
  wwi = [ordered]@{
    id = 'wwi'; title = 'Wide World Importers'; domain = 'Wholesale and supply chain'
    summary = 'Microsoft''s sample wholesale company: customers, suppliers, stock items, purchase orders, sales orders, invoices and warehouse transactions, with 98 foreign keys across 31 tables. The 17 temporal history (_Archive) tables are not included, and geography columns are stored as text (WKT).'
    source = 'Microsoft SQL Server samples, WideWorldImporters-Full.bak (OLTP), exported table by table to five formats.'
    license = 'MIT (Microsoft SQL Server samples, Copyright (c) Microsoft Corporation).'
    licenseStatus = 'ok'
    sizes = @([ordered]@{ id = 'base'; label = 'Base sample (about 24 MB as Parquet)' })
    manifest = 'wwi/base/manifest.json'
    tested = $true
    joinTitle = 'Join the sales tables'
    joinCheck = 'Invoice lines joined with invoices, customers, orders (optional), salespeople, delivery methods, stock items and package types: 228,265 rows on SQL Server 2025 and Azure SQL Database. All 98 relationships were checked on both platforms: every key has a match.'
    notes = 'Known limits (tested 2026-12-30 and 2026-12-31): the Border columns of application_countries and application_stateprovinces hold WKT text up to 449 KB. PolyBase infers varchar(8000), so a plain SELECT * fails with error 16507, and a JSON read declared varchar(8000) silently cuts the text short with no error. The SQL below declares them varchar(max). In CSV, booleans are stored as 1/0 and binary columns as hex; in JSON, binary columns are base64. Both read back the original bytes (tested 2026-12-31). Empty strings in CSV read as NULL. In CSV, application_systemparameters has one row whose ApplicationSettings value spans several lines; use the Parquet or Delta copy for that table.'
    # Text columns longer than 8,000 bytes (task 17 evidence: errors 16507 and 4863, and
    # silent truncation in JSON). The site declares them varchar(max) in every snippet.
    longText = @{ application_countries = @('Border'); application_stateprovinces = @('Border') }
  }
      finance = [ordered]@{
        id = 'finance'; title = 'Finance and trading'; domain = 'Capital markets'
        summary = 'Synthetic market and brokerage data: 8 exchanges, 500 securities, 20,000 accounts, two years of daily prices, 6.3 million intraday quotes and 5.2 million trades. Prices follow a random walk per security, and securities on the same exchange tend to move together; every quote and trade falls within that day''s low and high, during exchange hours, on trading days only.'
        source = 'Generated by Project Dataset (generator/generate_finance.py, seed 42). Same seed, same data.'
        license = 'MIT (Project Dataset). Synthetic: no real securities, accounts or prices.'
        licenseStatus = 'ok'
        sizes = @([ordered]@{ id = 'small'; label = 'Small (about 256 MB as Parquet)' })
        manifest = 'finance/small/manifest.json'
        tested = $true
        joinTitle = 'Join trades to securities, exchanges, accounts and prices'
        joinCheck = 'Trades joined with securities, exchanges, accounts and that day''s price (optional): 5,199,981 rows on SQL Server 2025 and Azure SQL Database. All 5 relationships were checked on both platforms: every key has a match.'
      }
      iot = [ordered]@{
        id = 'iot'; title = 'Manufacturing IoT'; domain = 'Manufacturing and sensors'
        summary = 'Synthetic sensor telemetry: 20 sites, 15 device models, 1,000 devices reporting every 5 minutes for 60 days (16.8 million readings), with gaps, out-of-range values, alerts tied to the reading that caused them, and maintenance history. Each reading has a short JSON payload column for OPENJSON demos.'
        source = 'Generated by Project Dataset (generator/generate_iot.py, seed 42). Same seed, same data.'
        license = 'MIT (Project Dataset). Synthetic.'
        licenseStatus = 'ok'
        sizes = @([ordered]@{ id = 'small'; label = 'Small (about 163 MB as Parquet)' })
        manifest = 'iot/small/manifest.json'
        tested = $true
        joinCheck = 'Alerts joined with the reading that caused them, the device, its site and model, and maintenance (optional): 10,157 rows on SQL Server 2025 and Azure SQL Database. All 6 relationships were checked on both platforms: every key has a match.'
      }
}
$meta.tpch.tested = $true; $meta.contoso.tested = $true

# DuckDB types in manifest.json -> the SQL types PolyBase infers for the same Parquet
# columns (as observed for TPC-H and Contoso).
function Convert-Type([string]$t) {
  switch -regex ($t) {
    '^VARCHAR$'        { 'varchar(8000)'; break }
    '^INTEGER$'        { 'int'; break }
    '^SMALLINT$'       { 'smallint'; break }
    '^BIGINT$'         { 'bigint'; break }
    '^BOOLEAN$'        { 'bit'; break }
    '^DATE$'           { 'date'; break }
    '^TIMESTAMP'       { 'datetime2(7)'; break }
    '^DOUBLE$'         { 'float'; break }
    '^FLOAT$'          { 'real'; break }
    '^BLOB$'           { 'varbinary(8000)'; break }
    '^DECIMAL\((.+)\)$' { "decimal($($Matches[1]))"; break }
    default            { throw "Unmapped manifest type: $t" }
  }
}

# Column types inferred by PolyBase (Azure SQL Database run)
$typesFile = Join-Path $root 'sql\polybase\results\02-azuresql.out'
$columns = @{}
Get-Content $typesFile -Encoding UTF8 | Where-Object { $_ -match '^(tpch|contoso)\|[a-z]+\|\d+\|[^|]+\|[^|]+\|[01]\|' } | ForEach-Object {
  $p = $_ -split '\|'
  $key = "$($p[0])/$($p[1])"
  if (-not $columns.ContainsKey($key)) { $columns[$key] = New-Object System.Collections.ArrayList }
  [void]$columns[$key].Add([ordered]@{ name = $p[3]; type = $p[4] })
}

# File sizes from the public listing
$sizes = @{}; $marker = $null
do {
  $u = "$blobBase`?restype=container&comp=list&maxresults=5000"; if ($marker) { $u += "&marker=$marker" }
  $r = Invoke-WebRequest $u -UseBasicParsing
  [xml]$x = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()).TrimStart([char]0xFEFF)
  foreach ($b in $x.EnumerationResults.Blobs.Blob) {
    $len = [int64]$b.Properties.'Content-Length'
    $m = [regex]::Match($b.Name, '^([^/]+)/([^/]+)/(csv|parquet|json|delta)/([^/]+)/')
    if ($len -gt 0 -and $m.Success) {
      $k = ($m.Groups[1..4] | ForEach-Object Value) -join '/'
      $sizes[$k] = [int64]$sizes[$k] + $len
    }
  }
  $marker = $x.EnumerationResults.NextMarker
} while ($marker)

# Per-snippet evidence from the PolyBase test harness (sql\polybase\harness):
# a snippet is "tested" only if it passed on both SQL Server 2025 and Azure SQL Database.
# Task 17 results load first; later runs (task 19: the current site SQL, retested; task 20:
# the WWI, Finance and IoT joins) replace earlier results for the same snippet.
$evidence = @{}
$retested = @{}
foreach ($run in '', 'task19\', 'task20\') {
  foreach ($platform in 'sqlserver', 'azuresql') {
    $file = Join-Path $root "sql\polybase\results\$($run)snippets-$platform.csv"
    if (-not (Test-Path $file)) { continue }
    foreach ($e in (Import-Csv $file)) {
      $k = "$($e.dataset)/$($e.table)/$($e.format)/$($e.snippet)"
      if (-not $evidence.ContainsKey($k) -or ($run -and $retested[$k] -ne $run)) { $evidence[$k] = @{} }
      $evidence[$k][$platform] = $e
      if ($run) { $retested[$k] = $run }
    }
  }
}
function Get-Status([string]$key, [bool]$changed) {
  if ($changed) { return [ordered]@{ status = 'untested'; changed = $true } }
  $e = $evidence[$key]
  if (-not $e -or $e.Count -lt 2) { return [ordered]@{ status = 'untested' } }
  $failedOn = @($e.Keys | Where-Object { $e[$_].status -ne 'pass' } | Sort-Object)
  if ($failedOn.Count -eq 0) { return [ordered]@{ status = 'tested' } }
  [ordered]@{ status = 'failed'; error = [string]$e[$failedOn[0]].error_number; failedOn = $failedOn }
}

$datasets = foreach ($d in $meta.Values) {
  $size = $d.sizes[0].id
  if ($d.manifest) {
    $r = Invoke-WebRequest "$blobBase/$($d.manifest)" -UseBasicParsing
    $m = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()).TrimStart([char]0xFEFF) | ConvertFrom-Json
    $d.rows = [ordered]@{}
    foreach ($t in $m.tables) {
      $d.rows[$t] = [int64]$m.validation.$t.expected_rows
      $columns["$($d.id)/$t"] = @($m.schema.$t | ForEach-Object { [ordered]@{ name = $_.column; type = (Convert-Type $_.type) } })
    }
    $d.relationships = @($m.relationships | ForEach-Object { , @($_.from, ($_.from_columns -join ', '), $_.to, ($_.to_columns -join ', ')) })
  }
  $long = if ($d.longText) { $d.longText } else { @{} }
  $tables = foreach ($t in $d.rows.Keys) {
    $bytes = [ordered]@{}
    foreach ($f in 'parquet', 'delta', 'csv', 'json') { $bytes[$f] = [int64]$sizes["$($d.id)/$size/$f/$t"] }
    $longCols = if ($long.ContainsKey($t)) { @($long[$t]) } else { @() }
    $cols = @($columns["$($d.id)/$t"] | ForEach-Object {
      $c = [ordered]@{ name = $_.name; type = $_.type }
      if ($longCols -contains $_.name) { $c.type = 'varchar(max)'; $c.long = $true }
      $c
    })
    # Snippets rewritten for long text stay untested until a later run retests them.
    $changed = $longCols.Count -gt 0 -and -not $retested.ContainsKey("$($d.id)/$t/parquet/querySql")
    $tests = [ordered]@{}
    foreach ($f in 'parquet', 'delta', 'csv', 'json') { $tests[$f] = Get-Status "$($d.id)/$t/$f/querySql" $changed }
    $tests['view'] = Get-Status "$($d.id)/$t/parquet/viewsSql-read" $changed
    [ordered]@{ name = $t; rows = $d.rows[$t]; bytes = $bytes; columns = $cols; tests = $tests }
  }
  # The views snippet creates the schema only if it's missing (it failed with 2714 when rerun in
  # task 17). It counts as tested only if a retest ran the schema, create and read steps everywhere.
  $viewKeys = @($evidence.Keys | Where-Object { $_ -like "$($d.id)/*/parquet/viewsSql-*" -and $retested.ContainsKey($_) })
  $viewStates = @($tables | ForEach-Object { $_.tests.view.status }) + @($viewKeys | ForEach-Object { (Get-Status $_ $false).status })
  $viewsStatus = if ($viewStates -contains 'failed') { 'failed' }
    elseif ($viewKeys.Count -gt 0 -and @($viewStates | Where-Object { $_ -ne 'tested' }).Count -eq 0) { 'tested' }
    else { 'untested' }
  $joinKeys = @($evidence.Keys | Where-Object { $_ -like "$($d.id)/*/parquet/JOINS-*" })
  $joinsStatus = if ($joinKeys.Count -eq 0) { 'untested' } elseif (@($joinKeys | Where-Object { (Get-Status $_ $false).status -ne 'tested' }).Count) { 'failed' } else { 'tested' }
  [ordered]@{
    id = $d.id; title = $d.title; domain = $d.domain; summary = $d.summary; source = $d.source
    license = $d.license; licenseStatus = $d.licenseStatus; sizes = $d.sizes; joinTitle = $d.joinTitle; joinCheck = $d.joinCheck; notes = $d.notes
    tested = [bool]$d.tested; typeSource = $(if ($d.manifest) { 'manifest' } else { 'polybase' })
    viewsStatus = $viewsStatus; joinsStatus = $joinsStatus
    tables = @($tables)
    relationships = @($d.relationships | ForEach-Object { [ordered]@{ from = $_[0]; fromCols = $_[1]; to = $_[2]; toCols = $_[3] } })
  }
}

$out = [ordered]@{
  generated = (Get-Date).ToString('yyyy-MM-dd')
  storage = [ordered]@{ account = $account; container = $container; blobBase = $blobBase; abs = "abs://$container@$account.blob.core.windows.net"; region = 'West US 3' }
  datasets = @($datasets)
}
$json = $out | ConvertTo-Json -Depth 10
$target = Join-Path $root 'site\data\datasets.js'
[IO.File]::WriteAllText($target, "// Generated by site\tools\build-data.ps1. Do not edit by hand.`nwindow.PD_DATA = $json;`n", (New-Object Text.UTF8Encoding $false))
"Wrote $target"
