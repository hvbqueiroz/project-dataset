(function () {
  'use strict';
  var D = window.PD_DATA;
  var SRC = 'ProjectDataset';
  var FORMATS = ['parquet', 'delta', 'csv', 'json'];
  var FORMAT_LABEL = { parquet: 'Parquet', delta: 'Delta', csv: 'CSV', json: 'JSON (newline-delimited)' };
  // Plain-language reasons for errors seen by the PolyBase test harness.
  var ERROR_REASON = {
    '16507': 'a text value is longer than the varchar(8000) PolyBase infers',
    '4863': 'a text value is longer than the declared column type',
    '4864': 'the CSV holds true/false, which doesn\'t load into bit; a data fix is in progress',
    '13612': 'the JSON holds binary data that isn\'t base64; a data fix is in progress',
    '2714': 'the object already exists'
  };

  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function fmtInt(n) { return Number(n).toLocaleString('en-US'); }
  function fmtBytes(b) {
    if (b >= 1e9) return (b / 1e9).toFixed(2) + ' GB';
    if (b >= 1e6) return (b / 1e6).toFixed(1) + ' MB';
    if (b >= 1e3) return (b / 1e3).toFixed(0) + ' KB';
    return b + ' B';
  }
  function q(name) { return '[' + String(name).replace(/]/g, ']]') + ']'; }
  function sum(arr, f) { return arr.reduce(function (a, x) { return a + f(x); }, 0); }

  // ---- SQL generators -------------------------------------------------------
  function setupSql(platform) {
    var lines = [];
    if (platform === 'sqlserver') {
      lines.push(
        '-- SQL Server 2025: enable PolyBase once per instance (sysadmin; no restart).',
        "EXEC sp_configure 'polybase enabled', 1;",
        'RECONFIGURE;',
        'GO',
        '');
    }
    lines.push(
      '-- Public, anonymous storage: no credential and no master key needed.',
      'CREATE EXTERNAL DATA SOURCE ' + SRC,
      "WITH (LOCATION = '" + D.storage.abs + "');");
    return lines.join('\n');
  }

  function path(d, size, fmt, t) { return d.id + '/' + size + '/' + fmt + '/' + t + '/'; }

  function hasLong(t) { return (t.columns || []).some(function (c) { return c.long; }); }

  // Explicit column list for Parquet/Delta, used only for tables with text longer than 8,000 bytes.
  function withList(t) {
    var cols = t.columns || [];
    var width = Math.max.apply(null, cols.map(function (c) { return q(c.name).length; }).concat([4]));
    return ' WITH (\n' + cols.map(function (c) {
      return '    ' + q(c.name) + new Array(width - q(c.name).length + 2).join(' ') + c.type;
    }).join(',\n') + '\n)';
  }

  function querySql(d, size, t, fmt) {
    var p = path(d, size, fmt, t.name);
    var cols = t.columns || [];
    var long = hasLong(t);
    if (fmt === 'parquet') {
      return (long ? '-- Long text: declare the columns so Border is read as varchar(max).\n' : '') +
        'SELECT TOP (100) *\nFROM OPENROWSET(\n    BULK \'' + p + '*.parquet\',\n    DATA_SOURCE = \'' + SRC +
        '\',\n    FORMAT = \'PARQUET\')' + (long ? withList(t) : '') + ' AS r;';
    }
    if (fmt === 'delta') {
      return '-- BULK points at the Delta table folder.\n' +
        (long ? '-- Long text: declare the columns so Border is read as varchar(max).\n' : '') +
        'SELECT TOP (100) *\nFROM OPENROWSET(\n    BULK \'' + p +
        '\',\n    DATA_SOURCE = \'' + SRC + '\',\n    FORMAT = \'DELTA\')' + (long ? withList(t) : '') + ' AS r;';
    }
    var width = Math.max.apply(null, cols.map(function (c) { return q(c.name).length; }).concat([4]));
    function pad(s) { return s + new Array(width - s.length + 2).join(' '); }
    if (fmt === 'csv') {
      return 'SELECT TOP (100) *\nFROM OPENROWSET(\n    BULK \'' + p + '*.csv\',\n    DATA_SOURCE     = \'' + SRC +
        '\',\n    FORMAT          = \'CSV\',\n    FIRSTROW        = 2,        -- skip the header row\n' +
        '    FIELDTERMINATOR = \',\',\n    ROWTERMINATOR   = \'0x0a\',\n    CODEPAGE        = \'65001\'\n) WITH (\n' +
        cols.map(function (c) { return '    ' + pad(q(c.name)) + c.type; }).join(',\n') + '\n) AS r;';
    }
    // json: one document per line, parsed with OPENJSON
    return '-- PolyBase has no FORMAT = \'JSON\': read one document per line, then parse it.\n' +
      'SELECT TOP (100) j.*\nFROM OPENROWSET(\n    BULK \'' + p + '*.json\',\n    DATA_SOURCE     = \'' + SRC +
      '\',\n    FORMAT          = \'CSV\',\n    FIELDTERMINATOR = \'0x0b\',\n    FIELDQUOTE      = \'0x0b\',\n' +
      '    ROWTERMINATOR   = \'0x0a\',\n    CODEPAGE        = \'65001\'\n) WITH (doc nvarchar(max)) AS r\n' +
      'CROSS APPLY OPENJSON(r.doc) WITH (\n' +
      cols.map(function (c) { return '    ' + pad(q(c.name)) + c.type + " '$." + c.name + "'"; }).join(',\n') +
      '\n) AS j;';
  }

  function viewsSql(d, size) {
    var out = ['-- Creates the schema only if it doesn\'t exist, so the script can be rerun.',
      'IF SCHEMA_ID(N\'' + d.id + '\') IS NULL EXEC (N\'CREATE SCHEMA ' + q(d.id) + '\');', 'GO', ''];
    d.tables.forEach(function (t) {
      out.push(
        'CREATE OR ALTER VIEW ' + q(d.id) + '.' + q(t.name) + ' AS',
        'SELECT * FROM OPENROWSET(',
        '    BULK \'' + path(d, size, 'parquet', t.name) + '*.parquet\',',
        '    DATA_SOURCE = \'' + SRC + '\',',
        '    FORMAT = \'PARQUET\')' + (hasLong(t) ? withList(t) : '') + ' AS r;',
        'GO');
    });
    return out.join('\n');
  }

  var JOINS = {
    tpch: [
      '-- Stage the needed columns once, then join. Joining many PolyBase views directly',
      '-- was very slow on SQL Server 2025 Express in our tests; staging took seconds.',
      'SELECT l_orderkey, l_partkey, l_suppkey, l_extendedprice, l_discount INTO #lineitem FROM tpch.lineitem;',
      'SELECT o_orderkey, o_custkey, o_orderdate INTO #orders FROM tpch.orders;',
      'SELECT c_custkey, c_nationkey INTO #customer FROM tpch.customer;',
      'SELECT n_nationkey, n_regionkey INTO #nation FROM tpch.nation;',
      'SELECT r_regionkey, r_name INTO #region FROM tpch.region;',
      'SELECT p_partkey INTO #part FROM tpch.part;',
      'SELECT s_suppkey INTO #supplier FROM tpch.supplier;',
      'SELECT ps_partkey, ps_suppkey INTO #partsupp FROM tpch.partsupp;',
      '',
      '-- All 8 tables: expect 600,572 rows (one per line item).',
      'SELECT COUNT_BIG(*) AS joined_lineitems',
      'FROM #lineitem  AS l',
      'JOIN #orders    AS o  ON o.o_orderkey   = l.l_orderkey',
      'JOIN #customer  AS c  ON c.c_custkey    = o.o_custkey',
      'JOIN #nation    AS n  ON n.n_nationkey  = c.c_nationkey',
      'JOIN #region    AS rg ON rg.r_regionkey = n.n_regionkey',
      'JOIN #part      AS p  ON p.p_partkey    = l.l_partkey',
      'JOIN #supplier  AS s  ON s.s_suppkey    = l.l_suppkey',
      'JOIN #partsupp  AS ps ON ps.ps_partkey  = l.l_partkey AND ps.ps_suppkey = l.l_suppkey;',
      '',
      '-- Revenue by customer region and year',
      'SELECT rg.r_name AS region, YEAR(o.o_orderdate) AS order_year,',
      '       SUM(l.l_extendedprice * (1 - l.l_discount)) AS revenue',
      'FROM #lineitem AS l',
      'JOIN #orders   AS o  ON o.o_orderkey   = l.l_orderkey',
      'JOIN #customer AS c  ON c.c_custkey    = o.o_custkey',
      'JOIN #nation   AS n  ON n.n_nationkey  = c.c_nationkey',
      'JOIN #region   AS rg ON rg.r_regionkey = n.n_regionkey',
      'GROUP BY rg.r_name, YEAR(o.o_orderdate)',
      'ORDER BY region, order_year;'
    ],
    contoso: [
      '-- Stage the needed columns once, then join. Joining many PolyBase views directly',
      '-- was very slow on SQL Server 2025 Express in our tests; staging took seconds.',
      'SELECT OrderKey, LineNumber, OrderDate, CustomerKey, StoreKey, ProductKey,',
      '       CurrencyCode, ExchangeRate, Quantity, NetPrice INTO #sales FROM contoso.sales;',
      'SELECT OrderKey, CustomerKey, StoreKey INTO #orders FROM contoso.orders;',
      'SELECT OrderKey, RowNumber, ProductKey INTO #orderrows FROM contoso.orderrows;',
      'SELECT CustomerKey INTO #customer FROM contoso.customer;',
      'SELECT ProductKey INTO #product FROM contoso.product;',
      'SELECT StoreKey, CountryName INTO #store FROM contoso.store;',
      'SELECT [Date], [Year] INTO #date FROM contoso.[date];',
      'SELECT [Date], FromCurrency, ToCurrency, Exchange INTO #currencyexchange FROM contoso.currencyexchange;',
      '',
      '-- All 8 tables: expect 2,349,091 sales lines.',
      'SELECT COUNT_BIG(*) AS matched_sales_lines',
      'FROM #sales            AS s',
      'JOIN #orders           AS o  ON o.OrderKey = s.OrderKey AND o.CustomerKey = s.CustomerKey AND o.StoreKey = s.StoreKey',
      'JOIN #orderrows        AS r  ON r.OrderKey = o.OrderKey AND r.RowNumber = s.LineNumber AND r.ProductKey = s.ProductKey',
      'JOIN #customer         AS c  ON c.CustomerKey = o.CustomerKey',
      'JOIN #product          AS p  ON p.ProductKey = r.ProductKey',
      'JOIN #store            AS st ON st.StoreKey = o.StoreKey',
      'JOIN #date             AS d  ON d.[Date] = s.OrderDate',
      "JOIN #currencyexchange AS x  ON x.[Date] = d.[Date] AND x.FromCurrency = s.CurrencyCode AND x.ToCurrency = 'USD';",
      '',
      '-- Net sales in USD by store country and year',
      'SELECT st.CountryName AS store_country, d.[Year] AS order_year,',
      '       SUM(s.Quantity * s.NetPrice * s.ExchangeRate) AS net_sales_usd',
      'FROM #sales AS s',
      'JOIN #store AS st ON st.StoreKey = s.StoreKey',
      'JOIN #date  AS d  ON d.[Date] = s.OrderDate',
      'GROUP BY st.CountryName, d.[Year]',
      'ORDER BY store_country, order_year;'
    ],
    wwi: [
      '-- Stage only the columns needed for this example.',
      'SELECT InvoiceID, StockItemID, PackageTypeID, ExtendedPrice INTO #sales_invoicelines FROM wwi.sales_invoicelines;',
      'SELECT InvoiceID, CustomerID, OrderID, SalespersonPersonID, DeliveryMethodID, InvoiceDate INTO #sales_invoices FROM wwi.sales_invoices;',
      'SELECT CustomerID, CustomerCategoryID INTO #sales_customers FROM wwi.sales_customers;',
      'SELECT OrderID INTO #sales_orders FROM wwi.sales_orders;',
      'SELECT PersonID INTO #application_people FROM wwi.application_people;',
      'SELECT DeliveryMethodID INTO #application_deliverymethods FROM wwi.application_deliverymethods;',
      'SELECT StockItemID INTO #warehouse_stockitems FROM wwi.warehouse_stockitems;',
      'SELECT PackageTypeID INTO #warehouse_packagetypes FROM wwi.warehouse_packagetypes;',
      '-- Join check: expect 228,265 rows. Orders are optional on invoices.',
      'SELECT COUNT_BIG(*) AS joined_rows',
      'FROM #sales_invoicelines l',
      'JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID',
      'JOIN #sales_customers c ON c.CustomerID = i.CustomerID',
      'LEFT JOIN #sales_orders o ON o.OrderID = i.OrderID',
      'JOIN #application_people p ON p.PersonID = i.SalespersonPersonID',
      'JOIN #application_deliverymethods d ON d.DeliveryMethodID = i.DeliveryMethodID',
      'JOIN #warehouse_stockitems s ON s.StockItemID = l.StockItemID',
      'JOIN #warehouse_packagetypes k ON k.PackageTypeID = l.PackageTypeID;',
      '-- Invoiced amount by customer category ID and year',
      'SELECT c.CustomerCategoryID, YEAR(i.InvoiceDate) AS invoice_year,',
      '       SUM(l.ExtendedPrice) AS invoiced_amount',
      'FROM #sales_invoicelines l',
      'JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID',
      'JOIN #sales_customers c ON c.CustomerID = i.CustomerID',
      'GROUP BY c.CustomerCategoryID, YEAR(i.InvoiceDate)',
      'ORDER BY c.CustomerCategoryID, invoice_year;'
    ],
    finance: [
      '-- Stage only the columns needed for this example.',
      'SELECT account_id, security_id, trade_ts, quantity, price INTO #trade FROM finance.trade;',
      'SELECT security_id, exchange_id INTO #security FROM finance.security;',
      'SELECT exchange_id, code INTO #exchange FROM finance.exchange;',
      'SELECT account_id INTO #account FROM finance.account;',
      'SELECT security_id, trade_date INTO #daily_price FROM finance.daily_price;',
      '-- Join check: expect 5,199,981 rows. Daily prices are optional on the trade date.',
      'SELECT COUNT_BIG(*) AS joined_rows',
      'FROM #trade t',
      'JOIN #security s ON s.security_id = t.security_id',
      'JOIN #exchange e ON e.exchange_id = s.exchange_id',
      'JOIN #account a ON a.account_id = t.account_id',
      'LEFT JOIN #daily_price p ON p.security_id = t.security_id',
      '    AND p.trade_date = CAST(t.trade_ts AS date);',
      '-- Traded notional by exchange and calendar month',
      'SELECT e.code, YEAR(t.trade_ts) AS trade_year, MONTH(t.trade_ts) AS trade_month,',
      '       SUM(t.quantity * t.price) AS traded_notional',
      'FROM #trade t',
      'JOIN #security s ON s.security_id = t.security_id',
      'JOIN #exchange e ON e.exchange_id = s.exchange_id',
      'GROUP BY e.code, YEAR(t.trade_ts), MONTH(t.trade_ts)',
      'ORDER BY e.code, trade_year, trade_month;'
    ],
    iot: [
      '-- Stage only the columns needed for this example.',
      'SELECT device_id, reading_ts INTO #reading FROM iot.reading;',
      'SELECT device_id, reading_ts INTO #alert FROM iot.alert;',
      'SELECT device_id, site_id, model_id INTO #device FROM iot.device;',
      'SELECT site_id, name INTO #site FROM iot.site;',
      'SELECT model_id, model_name INTO #device_model FROM iot.device_model;',
      'SELECT device_id INTO #maintenance FROM iot.maintenance;',
      '-- Join check: expect 10,157 rows. Maintenance is optional and deduplicated by device.',
      'SELECT COUNT_BIG(*) AS joined_rows',
      'FROM #alert a',
      'JOIN #reading r ON r.device_id = a.device_id AND r.reading_ts = a.reading_ts',
      'JOIN #device d ON d.device_id = r.device_id',
      'JOIN #site s ON s.site_id = d.site_id',
      'JOIN #device_model m ON m.model_id = d.model_id',
      'LEFT JOIN (SELECT DISTINCT device_id FROM #maintenance) mt ON mt.device_id = d.device_id;',
      '-- Linked alerts per 1,000 readings by site and model (aggregate per device first)',
      'WITH reading_counts AS (',
      '    SELECT device_id, COUNT_BIG(*) AS n FROM #reading GROUP BY device_id',
      '), alert_counts AS (',
      '    SELECT a.device_id, COUNT_BIG(*) AS n FROM #alert a',
      '    WHERE EXISTS (SELECT 1 FROM #reading r WHERE r.device_id = a.device_id',
      '                  AND r.reading_ts = a.reading_ts)',
      '    GROUP BY a.device_id',
      ')',
      'SELECT s.name AS site, m.model_name, SUM(r.n) AS readings,',
      '       SUM(COALESCE(a.n, 0)) AS linked_alerts,',
      '       CAST(SUM(COALESCE(a.n, 0)) * 1000.000000 / SUM(r.n) AS decimal(18,4)) AS alerts_per_1000',
      'FROM reading_counts r JOIN #device d ON d.device_id = r.device_id',
      'JOIN #site s ON s.site_id = d.site_id',
      'JOIN #device_model m ON m.model_id = d.model_id',
      'LEFT JOIN alert_counts a ON a.device_id = d.device_id',
      'GROUP BY s.name, m.model_name ORDER BY s.name, m.model_name;'
    ]
  };

  // ---- UI helpers -------------------------------------------------------------
  // status: 'tested' | 'untested' | {status, error, failedOn, changed} from build-data.ps1
  function snippet(label, sql, status) {
    var s = typeof status === 'string' ? { status: status } : (status || {});
    var badge = '', note = '';
    if (s.status === 'tested') {
      badge = '<span class="pill ok">Tested on both platforms</span>';
    } else if (s.status === 'failed') {
      var on = (s.failedOn || []).map(function (p) { return p === 'azuresql' ? 'Azure SQL Database' : 'SQL Server 2025'; }).join(' and ');
      badge = '<span class="pill bad">Fails: error ' + esc(s.error) + '</span>';
      note = '<p class="notice">This exact SQL failed in our tests' + (on ? ' on ' + esc(on) : '') + ' with error ' + esc(s.error) +
        (ERROR_REASON[s.error] ? ': ' + esc(ERROR_REASON[s.error]) : '') + '.</p>';
    } else if (s.status === 'untested') {
      badge = '<span class="pill warn">Not tested yet</span>';
      if (s.changed) { note = '<p class="notice">Rewritten after a test failure (declares long text as varchar(max)). The new version hasn\'t been retested yet.</p>'; }
    }
    return note + '<div class="snippet"><div class="label">' + esc(label) + ' ' + badge + '</div>' +
      '<button type="button" data-copy>Copy</button><pre><code>' + esc(sql) + '</code></pre></div>';
  }

  function tabs(id, items, selected) {
    // items: [{key, label, html}]
    var head = '<div class="tabs" role="tablist" data-tabs="' + id + '">' + items.map(function (it) {
      return '<button type="button" role="tab" data-key="' + it.key + '" aria-selected="' + (it.key === selected) + '">' +
        esc(it.label) + '</button>';
    }).join('') + '</div>';
    var body = items.map(function (it) {
      return '<div class="tabpanel" role="tabpanel" data-panel="' + id + ':' + it.key + '"' +
        (it.key === selected ? '' : ' hidden') + '>' + it.html + '</div>';
    }).join('');
    return head + body;
  }

  document.addEventListener('click', function (e) {
    var btn = e.target.closest('button');
    if (!btn) return;
    if (btn.hasAttribute('data-copy')) {
      var text = btn.parentNode.querySelector('pre').innerText;
      navigator.clipboard.writeText(text).then(function () {
        btn.textContent = 'Copied';
        setTimeout(function () { btn.textContent = 'Copy'; }, 1500);
      });
    }
    var group = btn.parentNode.getAttribute('data-tabs');
    if (group) {
      Array.prototype.forEach.call(btn.parentNode.children, function (b) { b.setAttribute('aria-selected', b === btn); });
      Array.prototype.forEach.call(document.querySelectorAll('[data-panel^="' + group + ':"]'), function (p) {
        p.hidden = p.getAttribute('data-panel') !== group + ':' + btn.getAttribute('data-key');
      });
    }
  });

  function datasetTotals(d) {
    var totals = {};
    FORMATS.forEach(function (f) { totals[f] = sum(d.tables, function (t) { return t.bytes[f] || 0; }); });
    return totals;
  }

  // ---- Pages --------------------------------------------------------------------
  function renderHome(el) {
    var cards = D.datasets.map(function (d) {
      var totals = datasetTotals(d);
      return '<div class="card"><h3><a href="dataset.html?id=' + d.id + '">' + esc(d.title) + '</a></h3>' +
        '<div class="domain">' + esc(d.domain) + '</div><p>' + esc(d.summary) + '</p>' +
        '<div class="facts"><span class="pill">' + d.tables.length + ' related tables</span>' +
        '<span class="pill">' + fmtInt(sum(d.tables, function (t) { return t.rows; })) + ' rows</span>' +
        '<span class="pill">' + esc(d.sizes[0].id) + '</span>' +
        (d.tested ? '' : '<span class="pill warn">Not tested with PolyBase yet</span>') +
        FORMATS.map(function (f) { return '<span class="pill">' + FORMAT_LABEL[f].split(' ')[0] + ' ' + fmtBytes(totals[f]) + '</span>'; }).join('') +
        '</div><a href="dataset.html?id=' + d.id + '">Tables, relationships and SQL &rarr;</a></div>';
    }).join('');
    var first = D.datasets[0];
    var nation = first.tables.filter(function (t) { return t.name === 'nation'; })[0] || first.tables[0];
    el.innerHTML =
      '<h1>Related datasets you can query from SQL, with no setup</h1>' +
      '<p class="lead">Multi-table datasets (whole databases, not single files) in CSV, Parquet, JSON and Delta on public Azure Blob Storage. ' +
      'Point PolyBase at them from SQL Server 2025 or Azure SQL Database and start querying: no download, no credential.</p>' +
      '<h2>Datasets</h2><div class="cards">' + cards + '</div>' +
      '<h2>Quick start</h2><p>Create the data source once, then query any table.</p>' +
      tabs('qs', [
        { key: 'sqlserver', label: 'SQL Server 2025', html: snippet('1. Data source', setupSql('sqlserver'), 'tested') },
        { key: 'azuresql', label: 'Azure SQL Database', html: snippet('1. Data source', setupSql('azuresql'), 'tested') }
      ], 'sqlserver') +
      snippet('2. First query', querySql(first, first.sizes[0].id, nation, 'parquet'), 'tested') +
      '<div class="notice info">Running in Azure? The storage is in <strong>' + esc(D.storage.region) +
      '</strong>; databases in the same region read it fastest. ' +
      'See <a href="compatibility.html">what works where</a>.</div>';
  }

  function renderDataset(el) {
    var id = new URLSearchParams(location.search).get('id') || D.datasets[0].id;
    var d = D.datasets.filter(function (x) { return x.id === id; })[0];
    if (!d) { el.innerHTML = '<h1>Dataset not found</h1><p><a href="index.html">All datasets</a></p>'; return; }
    document.title = d.title + ' | Project Dataset';
    var size = d.sizes[0].id;
    var totals = datasetTotals(d);

    var sizeRows = FORMATS.map(function (f) {
      return '<tr><td>' + FORMAT_LABEL[f] + '</td><td class="num">' + fmtBytes(totals[f]) + '</td><td><code>' +
        esc(D.storage.blobBase + '/' + d.id + '/' + size + '/' + f + '/') + '</code></td></tr>';
    }).join('');

    var tableOptions = d.tables.map(function (t) { return '<option value="' + t.name + '">' + t.name + '</option>'; }).join('');

    var tableDetails = d.tables.map(function (t) {
      var rels = d.relationships.filter(function (r) { return r.from === t.name || r.to === t.name; });
      return '<details class="table"><summary><strong>' + esc(t.name) + '</strong><span>' + fmtInt(t.rows) + ' rows</span>' +
        '<span class="n">' + t.columns.length + ' columns &middot; Parquet ' + fmtBytes(t.bytes.parquet) + '</span></summary>' +
        '<div class="body"><table><thead><tr><th>Column</th><th>' + (d.typeSource === 'polybase' ? 'SQL type (inferred by PolyBase)' : 'SQL type (expected, from the source)') + '</th></tr></thead><tbody>' +
        t.columns.map(function (c) { return '<tr><td><code>' + esc(c.name) + '</code></td><td><code>' + esc(c.type) + '</code></td></tr>'; }).join('') +
        '</tbody></table>' +
        (rels.length ? '<p><strong>Relationships:</strong></p><ul>' + rels.map(function (r) {
          return '<li><code>' + esc(r.from) + '(' + esc(r.fromCols) + ')</code> &rarr; <code>' + esc(r.to) + '(' + esc(r.toCols) + ')</code></li>';
        }).join('') + '</ul>' : '') +
        '<p><a href="' + esc(D.storage.blobBase + '/' + path(d, size, 'parquet', t.name) + t.name + '.parquet') + '">Download Parquet</a></p>' +
        '</div></details>';
    }).join('');

    var relRows = d.relationships.map(function (r) {
      return '<tr><td><code>' + esc(r.from) + '</code></td><td><code>' + esc(r.fromCols) + '</code></td><td>&rarr;</td><td><code>' +
        esc(r.to) + '</code></td><td><code>' + esc(r.toCols) + '</code></td></tr>';
    }).join('');

    el.innerHTML =
      '<p><a href="index.html">&larr; All datasets</a></p>' +
      '<h1>' + esc(d.title) + '</h1><p class="lead">' + esc(d.summary) + '</p>' +
      '<div class="facts"><span class="pill">' + esc(d.domain) + '</span><span class="pill">' + d.tables.length + ' related tables</span>' +
      '<span class="pill">' + fmtInt(sum(d.tables, function (t) { return t.rows; })) + ' rows</span><span class="pill">Size: ' + esc(d.sizes[0].label) + '</span></div>' +
      '<div class="notice' + (d.licenseStatus === 'ok' ? ' info' : '') + '"><strong>Source:</strong> ' + esc(d.source) +
      '<br><strong>License:</strong> ' + esc(d.license) + '</div>' +
      (d.tested ? '' : '<div class="notice"><strong>Not tested with PolyBase yet.</strong> The files are published and row counts were checked with DuckDB, but the SQL below hasn\'t been run on SQL Server or Azure SQL Database for this dataset yet.</div>') +
      (d.notes ? '<div class="notice"><strong>' + esc(d.notes.split(':')[0]) + ':</strong>' + esc(d.notes.slice(d.notes.indexOf(':') + 1)) + '</div>' : '') +

      '<h2>1. Create the data source</h2>' +
      tabs('setup', [
        { key: 'sqlserver', label: 'SQL Server 2025', html: snippet('Run once', setupSql('sqlserver'), 'tested') },
        { key: 'azuresql', label: 'Azure SQL Database', html: snippet('Run once', setupSql('azuresql'), 'tested') }
      ], 'sqlserver') +

      '<h2>2. Query a table in any format</h2>' +
      '<p><label>Table: <select id="tablePick">' + tableOptions + '</select></label></p><div id="queryTabs"></div>' +

      '<h2>3. Turn it into a database</h2><p>One view per table over Parquet. After this, query <code>' + esc(d.id) +
      '.' + esc(d.tables[0].name) + '</code> like a local table.</p>' +
      snippet('Views', viewsSql(d, size), d.viewsStatus || 'untested') +

      (JOINS[d.id] ? '<h2>4. ' + esc(d.joinTitle || ('Join all ' + d.tables.length + ' tables')) + '</h2><p>' + esc(d.joinCheck) + '</p>' +
        snippet('Join check and example query (needs step 3)', JOINS[d.id].join('\n'), d.joinsStatus || 'untested') :
        '<h2>4. Join the tables</h2><p>A tested join example for this dataset is in progress. Until then, join the step 3 views using the relationships below. ' +
        'Stage the columns you need into temp tables first (<code>SELECT ... INTO #t</code>): joining many PolyBase views directly was slow in our tests.</p>') +

      '<h2>Tables</h2>' + tableDetails +
      '<h2>Relationships</h2><table><thead><tr><th>Table</th><th>Columns</th><th></th><th>References</th><th>Columns</th></tr></thead><tbody>' +
      relRows + '</tbody></table>' +
      '<h2>Files</h2><table><thead><tr><th>Format</th><th class="num">Size</th><th>Folder (one subfolder per table)</th></tr></thead><tbody>' +
      sizeRows + '</tbody></table>';

    var pick = document.getElementById('tablePick');
    function renderQueries() {
      var t = d.tables.filter(function (x) { return x.name === pick.value; })[0];
      var current = document.querySelector('[data-tabs="fmt"] [aria-selected="true"]');
      var sel = current ? current.getAttribute('data-key') : 'parquet';
      document.getElementById('queryTabs').innerHTML = tabs('fmt', FORMATS.map(function (f) {
        var status = (t.tests && t.tests[f]) || 'untested';
        return { key: f, label: FORMAT_LABEL[f] + ' (' + fmtBytes(t.bytes[f]) + ')', html: snippet(t.name + ' as ' + FORMAT_LABEL[f], querySql(d, size, t, f), status) };
      }), sel);
    }
    pick.addEventListener('change', renderQueries);
    renderQueries();
  }

  function renderCompat(el) {
    function row(label, a, b) {
      return '<tr><td>' + label + '</td><td>' + a + '</td><td>' + b + '</td></tr>';
    }
    var ok = '<span class="pill ok">Works</span>', no = '<span class="pill bad">Not supported</span>';
    el.innerHTML =
      '<h1>What works where</h1><p class="lead">Every published table was read through PolyBase on both platforms, with row counts checked against the generator. ' +
            'TPC-H and Contoso tested 2026-12-27; Wide World Importers, Finance and IoT 2026-12-28. On 2026-12-31 every SQL snippet on the dataset pages was rerun on both platforms against the current files, and all passed.</p>' +
      '<h2>Formats, through Azure Blob Storage (<code>abs://</code>)</h2>' +
      '<table class="matrix"><thead><tr><th>Format</th><th>SQL Server 2025</th><th>Azure SQL Database</th></tr></thead><tbody>' +
      row('Parquet', ok, ok) +
      row('Delta', ok + ' incl. <code>timestampNtz</code>', ok + ' incl. <code>timestampNtz</code>') +
      row('CSV', ok, ok) +
      row('JSON (newline-delimited, read as text + <code>OPENJSON</code>)', ok, ok) +
      '</tbody></table>' +
      '<p>TPC-H and Contoso: 16 tables &times; 4 formats = 64 checks per platform, all passed. Wide World Importers: 31 tables &times; 4 formats = 124 checks per platform, 119 passed and 5 warnings, 0 failures (see below). Finance and IoT: 12 tables &times; 4 formats = 48 checks per platform, all passed. Typed reads (a column list for CSV, <code>OPENJSON ... WITH</code> for JSON) were compared value by value with DuckDB on 2026-12-31: all matched, except that empty strings in CSV read as NULL. ' +
      'Delta: Azure SQL Database documents Delta 1.0, but also read the Contoso tables that use the newer <code>timestampNtz</code> table feature.</p>' +
      '<h2>Known limits</h2><ul>' +
      '<li><strong>Text longer than 8,000 bytes.</strong> PolyBase infers <code>varchar(8000)</code> for Parquet and Delta text. A value longer than that fails with error 16507 (data would be truncated) instead of being cut off. Fix: declare the column as <code>varchar(max)</code> in a <code>WITH</code> clause, for example <code>WITH (CountryID int, Border varchar(max))</code>. Tested 2026-12-28 on both platforms, Parquet and Delta: full values returned (up to 448,816 bytes). Seen with Wide World Importers country and state borders (WKT up to 449 KB).</li>' +
      '<li><strong>Line breaks inside CSV values.</strong> Reading CSV one line at a time splits a quoted value that contains line breaks into several rows. Seen with one Wide World Importers settings row. Use the Parquet or Delta copy.</li></ul>' +
      '<h2>Azure Data Lake Storage Gen2 (<code>adls://</code>)</h2>' +
      '<table class="matrix"><thead><tr><th>Access</th><th>SQL Server 2025</th><th>Azure SQL Database</th></tr></thead><tbody>' +
      row('No credential', ok + ' anonymous', '<span class="pill bad">Fails (error 4860)</span>') +
      row('No credential, user has Storage Blob Data Reader', '&mdash;', ok) +
      '</tbody></table>' +
      '<div class="notice">On Azure SQL Database, an <code>adls://</code> data source with no credential connects as the signed-in Microsoft Entra user, ' +
      'not anonymously, so public access doesn\'t apply. Use <code>abs://</code> for these public datasets. Being discussed with the product team.</div>' +
      '<h2>Performance note</h2><p>On SQL Server 2025 Express, joining eight PolyBase views directly ran for over 90 minutes. Copying the needed columns ' +
      'into temp tables first took seconds, which is why the join examples stage data. Not yet checked on other editions.</p>' +
      '<h2>Large files (about 10 GB per dataset)</h2><p>Finance and IoT also have large versions (Parquet and Delta, about 10 GB each; not listed on the dataset pages yet). ' +
      'Tested 2026-12-31 with 8 analytical queries per dataset and a 30-minute limit per query. SQL Server 2025 Express on a small desktop (Intel Core i5-12500T, 32 GB RAM) answered all 16 directly; the slowest took about 12 minutes. ' +
      'Azure SQL Database on the free offer answered 6 directly. The other 10 hit the limit: 9 finished after copying the needed columns into tables first, and 1 failed when that copy filled <code>tempdb</code> (error 40544). Every answer matched DuckDB.</p>' +
      '<h2>Test environment</h2><ul><li>SQL Server 2025 Express 17.0.1165.4</li><li>Azure SQL Database 12.0.2000.8 (West US 3)</li>' +
      '<li>Latest full rerun: 2026-12-31</li><li>Storage: <code>' + esc(D.storage.blobBase) + '</code>, anonymous read and list</li></ul>';
  }

  var main = document.getElementById('app');
  var page = document.body.getAttribute('data-page');
  ({ home: renderHome, dataset: renderDataset, compat: renderCompat })[page](main);
  var foot = document.getElementById('generated');
  if (foot) foot.textContent = D.generated;
})();
