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

$datasets = foreach ($d in $meta.Values) {
  $size = $d.sizes[0].id
  $tables = foreach ($t in $d.rows.Keys) {
    $bytes = [ordered]@{}
    foreach ($f in 'parquet', 'delta', 'csv', 'json') { $bytes[$f] = [int64]$sizes["$($d.id)/$size/$f/$t"] }
    [ordered]@{ name = $t; rows = $d.rows[$t]; bytes = $bytes; columns = @($columns["$($d.id)/$t"]) }
  }
  [ordered]@{
    id = $d.id; title = $d.title; domain = $d.domain; summary = $d.summary; source = $d.source
    license = $d.license; licenseStatus = $d.licenseStatus; sizes = $d.sizes; joinCheck = $d.joinCheck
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
