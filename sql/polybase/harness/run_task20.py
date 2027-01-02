"""Generate and verify Task 20 join snippets against the published Parquet views."""

import argparse
from collections import Counter
from contextlib import contextmanager
import csv
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
from time import perf_counter

import duckdb

ROOT = Path(r"\\NAS\home\Git\ProjectDataset")
sys.path.insert(0, str(ROOT / "sql" / "polybase" / "harness"))
import run_task19 as previous
import run_suite as h

SIZES = {"wwi": "base", "finance": "small", "iot": "small"}
GEN = h.POLYBASE / "generated" / "task20"
OUT = h.POLYBASE / "results" / "task20"
METRICS = ("child_rows", "non_null", "matched", "orphans", "duplicate_parent_keys")
REL_FIELDS = ("dataset", "child", "child_columns", "parent", "parent_columns",
              *METRICS, "duckdb_orphans", "status", "seconds")

EXAMPLES = {
    "wwi": (
        {
            "sales_invoicelines": "InvoiceID, StockItemID, PackageTypeID, ExtendedPrice",
            "sales_invoices": "InvoiceID, CustomerID, OrderID, SalespersonPersonID, DeliveryMethodID, InvoiceDate",
            "sales_customers": "CustomerID, CustomerCategoryID",
            "sales_orders": "OrderID",
            "application_people": "PersonID",
            "application_deliverymethods": "DeliveryMethodID",
            "warehouse_stockitems": "StockItemID",
            "warehouse_packagetypes": "PackageTypeID",
        },
        """FROM #sales_invoicelines l
JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN #sales_customers c ON c.CustomerID = i.CustomerID
LEFT JOIN #sales_orders o ON o.OrderID = i.OrderID
JOIN #application_people p ON p.PersonID = i.SalespersonPersonID
JOIN #application_deliverymethods d ON d.DeliveryMethodID = i.DeliveryMethodID
JOIN #warehouse_stockitems s ON s.StockItemID = l.StockItemID
JOIN #warehouse_packagetypes k ON k.PackageTypeID = l.PackageTypeID""",
        "Invoiced amount by customer category ID and year",
        """SELECT c.CustomerCategoryID, YEAR(i.InvoiceDate) AS invoice_year,
       SUM(l.ExtendedPrice) AS invoiced_amount
FROM #sales_invoicelines l
JOIN #sales_invoices i ON i.InvoiceID = l.InvoiceID
JOIN #sales_customers c ON c.CustomerID = i.CustomerID
GROUP BY c.CustomerCategoryID, YEAR(i.InvoiceDate)
ORDER BY c.CustomerCategoryID, invoice_year;""",
    ),
    "finance": (
        {
            "trade": "account_id, security_id, trade_ts, quantity, price",
            "security": "security_id, exchange_id",
            "exchange": "exchange_id, code",
            "account": "account_id",
            "daily_price": "security_id, trade_date",
        },
        """FROM #trade t
JOIN #security s ON s.security_id = t.security_id
JOIN #exchange e ON e.exchange_id = s.exchange_id
JOIN #account a ON a.account_id = t.account_id
LEFT JOIN #daily_price p ON p.security_id = t.security_id
    AND p.trade_date = CAST(t.trade_ts AS date)""",
        "Traded notional by exchange and calendar month",
        """SELECT e.code, YEAR(t.trade_ts) AS trade_year, MONTH(t.trade_ts) AS trade_month,
       SUM(t.quantity * t.price) AS traded_notional
FROM #trade t
JOIN #security s ON s.security_id = t.security_id
JOIN #exchange e ON e.exchange_id = s.exchange_id
GROUP BY e.code, YEAR(t.trade_ts), MONTH(t.trade_ts)
ORDER BY e.code, trade_year, trade_month;""",
    ),
    "iot": (
        {
            "reading": "device_id, reading_ts",
            "alert": "device_id, reading_ts",
            "device": "device_id, site_id, model_id",
            "site": "site_id, name",
            "device_model": "model_id, model_name",
            "maintenance": "device_id",
        },
        """FROM #alert a
JOIN #reading r ON r.device_id = a.device_id AND r.reading_ts = a.reading_ts
JOIN #device d ON d.device_id = r.device_id
JOIN #site s ON s.site_id = d.site_id
JOIN #device_model m ON m.model_id = d.model_id
LEFT JOIN (SELECT DISTINCT device_id FROM #maintenance) mt ON mt.device_id = d.device_id""",
        "Linked alerts per 1,000 readings by site and model (aggregate per device first)",
        """WITH reading_counts AS (
    SELECT device_id, COUNT_BIG(*) AS n FROM #reading GROUP BY device_id
), alert_counts AS (
    SELECT a.device_id, COUNT_BIG(*) AS n FROM #alert a
    WHERE EXISTS (SELECT 1 FROM #reading r WHERE r.device_id = a.device_id
                  AND r.reading_ts = a.reading_ts)
    GROUP BY a.device_id
)
SELECT s.name AS site, m.model_name, SUM(r.n) AS readings,
       SUM(COALESCE(a.n, 0)) AS linked_alerts,
       CAST(SUM(COALESCE(a.n, 0)) * 1000.000000 / SUM(r.n) AS decimal(18,4)) AS alerts_per_1000
FROM reading_counts r JOIN #device d ON d.device_id = r.device_id
JOIN #site s ON s.site_id = d.site_id
JOIN #device_model m ON m.model_id = d.model_id
LEFT JOIN alert_counts a ON a.device_id = d.device_id
GROUP BY s.name, m.model_name ORDER BY s.name, m.model_name;""",
    ),
}


def stamp():
    return datetime.now(timezone.utc).isoformat()


def save(path, data):
    if path.exists():
        h.ensure(path.read_bytes() == data, f"Existing evidence differs: {path}")
        return
    with path.open("xb") as file:
        file.write(data)


def save_json(path, data):
    save(path, (json.dumps(data, indent=2) + "\n").encode())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def metadata():
    site, picked, _ = h.inputs([f"{ds}/{size}" for ds, size in SIZES.items()])
    sites = ROOT / "site"
    inputs = [sites / "assets" / "app.js", sites / "data" / "datasets.js"]
    fingerprints = {str(p.relative_to(ROOT)): digest(p) for p in inputs}
    manifests = {ds: previous.manifest(ds, size) for ds, size in SIZES.items()}
    fingerprints.update({f"data/{ds}/{size}/manifest.json": digest(previous.DATA / ds / size / "manifest.json")
                         for ds, size in SIZES.items()})
    payload = json.dumps({"source": h.read(inputs[0]), "data": site,
                          "selections": [(ds, size) for ds, size in SIZES.items()]})
    proc = subprocess.run(["node", "-e", h.SITE_GENERATOR], input=payload, encoding="utf-8",
                          stdout=subprocess.PIPE, check=True, timeout=30)
    snippets = json.loads(proc.stdout)
    relationships = {}
    differences = {}
    for entry in site["datasets"]:
        ds = entry["id"]
        if ds not in picked:
            continue
        cols = {table["name"]: {c["name"] for c in table["columns"]} for table in entry["tables"]}
        rows = [(r["from"], tuple(r["fromCols"].split(", ")), r["to"], tuple(r["toCols"].split(", ")))
                for r in entry["relationships"]]
        for child, left, parent, right in rows:
            h.ensure(len(left) == len(right) and set(left) <= cols[child] and set(right) <= cols[parent],
                     f"Invalid relationship: {ds}, {child}, {parent}")
        h.ensure(len(set(rows)) == len(rows), f"Duplicate relationships for {ds}")
        manifest = {(r["from"], tuple(r["from_columns"]), r["to"], tuple(r["to_columns"]))
                    for r in manifests[ds]["relationships"]}
        differences[ds] = {"site_only": sorted(set(rows) - manifest), "manifest_only": sorted(manifest - set(rows))}
        relationships[ds] = rows
        for table, selected in EXAMPLES[ds][0].items():
            h.ensure(set(selected.split(", ")) <= cols[table], f"Unlisted example column in {ds}.{table}")
    h.ensure(manifests["finance"]["keys"]["daily_price"] == ["security_id", "trade_date"],
             "Finance daily_price composite key differs")
    return snippets, relationships, differences, fingerprints, site["storage"]["abs"], manifests


def relationship_query(left, right, sqlserver=False):
    key = [f"k{n}" for n in range(len(left))]
    child_valid = " AND ".join(f"c.{k} IS NOT NULL" for k in key)
    parent_valid = " AND ".join(f"{k} IS NOT NULL" for k in key)
    eq = " AND ".join(f"p.{k} = c.{k}" for k in key)
    keys = ", ".join(key)
    count = "COUNT_BIG" if sqlserver else "COUNT"
    child, parent = ("#child", "#parent") if sqlserver else ("child_keys", "parent_keys")
    return f"""WITH parent_counts AS (
    SELECT {keys}, {count}(*) AS n FROM {parent} WHERE {parent_valid} GROUP BY {keys}
)
SELECT {count}(*),
    COALESCE(SUM(CAST(CASE WHEN {child_valid} THEN 1 ELSE 0 END AS bigint)), 0),
    COALESCE(SUM(CAST(CASE WHEN p.n IS NOT NULL THEN 1 ELSE 0 END AS bigint)), 0),
    COALESCE(SUM(CAST(CASE WHEN {child_valid} AND p.n IS NULL THEN 1 ELSE 0 END AS bigint)), 0),
    (SELECT {count}(*) FROM parent_counts WHERE n > 1)
FROM {child} c LEFT JOIN parent_counts p ON {eq};"""


def project(cols, quote):
    return ", ".join(f"{quote(c)} AS k{n}" for n, c in enumerate(cols))


def duck_example(sql):
    return re.sub(r"#(\w+)", r'"\1"', sql).replace("COUNT_BIG(", "COUNT(")


def prepare(meta):
    _, relationships, differences, fingerprints, _, manifests = meta
    GEN.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    expected = {"inputs": fingerprints, "relationship_differences": differences,
                "relationships": {}, "examples": {},
                "source_versions": {ds: m["versions"] for ds, m in manifests.items()},
                "bytes_per_format": {ds: m["bytes_per_format"] for ds, m in manifests.items()}}
    examples = {}
    for ds, size in SIZES.items():
        with duckdb.connect() as duck:
            tables = {t for child, _, parent, _ in relationships[ds] for t in (child, parent)} | EXAMPLES[ds][0].keys()
            for table in sorted(tables):
                relation = previous.local_relation(duck, ds, size, table)
                relation.create_view(table)
            answers = []
            for child, left, parent, right in relationships[ds]:
                duck.execute(f"CREATE OR REPLACE TEMP VIEW child_keys AS SELECT {project(left,h.dq)} FROM {h.dq(child)}")
                duck.execute(f"CREATE OR REPLACE TEMP VIEW parent_keys AS SELECT {project(right,h.dq)} FROM {h.dq(parent)}")
                values, = duck.execute(relationship_query(left, right)).fetchall()
                validation = manifests[ds]["validation"]
                h.ensure(values[0] == validation[child]["expected_rows"], f"Unexpected DuckDB child count: {ds}.{child}")
                answers.append(values)
            stage, joins, headline, analytical = EXAMPLES[ds]
            check = "SELECT COUNT_BIG(*) AS joined_rows\n" + joins + ";"
            check_rows = duck.execute(duck_example(check)).fetchall()
            analysis_rows = duck.execute(duck_example(analytical)).fetchall()
            expected["relationships"][ds] = answers
            expected["examples"][ds] = {"join_count": check_rows[0][0],
                                         "results": [{"rows": len(r), "sha256": h.hash_workload(r)}
                                                     for r in (check_rows, analysis_rows)]}
            statements = ["-- Stage only the columns needed for this example."] + [
                f"SELECT {cols} INTO #{name} FROM {ds}.{name};" for name, cols in stage.items()]
            note = {"wwi": "Orders are optional on invoices.",
                    "finance": "Daily prices are optional on the trade date.",
                    "iot": "Maintenance is optional and deduplicated by device."}[ds]
            statements.extend([f"-- Join check: expect {check_rows[0][0]:,} rows. {note}\n{check}",
                               f"-- {headline}\n{analytical}"])
            lines = "\n".join(statements).splitlines()
            h.ensure(len(lines) <= 40, f"Example is too long: {ds}")
            examples[ds] = lines
            save(GEN / f"{ds}-joins.sql", ("\n".join(lines) + "\n").encode())
            print(f"DuckDB {ds}/{size}: {len(answers)} relationships, {check_rows[0][0]:,} joined rows", flush=True)
    save_json(GEN / "site-joins.json", examples)
    save_json(OUT / "duckdb.json", expected)


@contextmanager
def csv_file(path, fields):
    partial = path.with_suffix(".csv.partial")
    h.ensure(not path.exists(), f"Result already exists: {path}")
    with partial.open("x", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=fields)
        writer.writeheader()
        def record(**row):
            writer.writerow(row)
            file.flush()
        yield record
    partial.rename(path)


def run(platform, meta, connection=None, max_seconds=None):
    snippets, relationships, _, fingerprints, location, _ = meta
    expected = json.loads((OUT / "duckdb.json").read_bytes())
    h.ensure(fingerprints == expected["inputs"], "Website inputs or manifests changed since the DuckDB run")
    examples = json.loads((GEN / "site-joins.json").read_bytes())
    trace = OUT / f"statements-{platform}.csv"
    with (connection() if connection else h.connect(platform)) as conn, \
         csv_file(trace, ("label","status","error_number","message","seconds")) as timings:
        class Runner(h.Runner):
            def run(self, sql, label, timeout=None, cleanup=False):
                result = super().run(sql, label, timeout, cleanup)
                timings(label=label, status=result.status, error_number=result.number,
                        message=result.message, seconds=f"{result.seconds:.6f}")
                return result

        runner = Runner(conn, 600, max_seconds)
        with runner.watchdog():
            version, = runner.required("SELECT DB_NAME(), CONVERT(varchar(32), SERVERPROPERTY('ProductVersion'));", "target")
            catalog_sql = """SELECT 'schema', name, '' FROM sys.schemas UNION ALL
SELECT 'object', SCHEMA_NAME(schema_id), name FROM sys.objects UNION ALL
SELECT 'source', name, location FROM sys.external_data_sources UNION ALL
SELECT 'database', name, '' FROM sys.databases;"""
            def catalog():
                return sorted(tuple(r) for r in runner.required(catalog_sql, "catalog inventory"))
            before = catalog()
            try:
                runner.required("SET NOCOUNT ON; SET XACT_ABORT OFF;", "session settings")
                with h.snippet_source(runner, snippets, platform, location), \
                     csv_file(OUT / f"relationships-{platform}.csv", REL_FIELDS) as relations, \
                     csv_file(OUT / f"snippets-{platform}.csv", h.SUITES["snippets"].split(",")) as results:
                    for ds, size in SIZES.items():
                        print(f"{platform}: {ds}/{size}, {len(relationships[ds])} relationships", flush=True)
                        try:
                            def views():
                                for index, sql in enumerate(h.batches(snippets[ds]["views"])):
                                    runner.required(sql, f"{ds} site views {index}")
                            def restore():
                                state, = runner.required("SELECT XACT_STATE();", f"{ds} transaction state", cleanup=True)
                                if state[0] != 1:
                                    runner.required("IF @@TRANCOUNT > 0 ROLLBACK;", f"{ds} recover rollback", cleanup=True)
                                    runner.required("BEGIN TRANSACTION;", f"{ds} recreate transaction")
                                    views()
                            restore()
                            for index, ((child, left, parent, right), baseline) in enumerate(
                                    zip(relationships[ds], expected["relationships"][ds], strict=True), 1):
                                started = perf_counter()
                                label = f"{ds} relationship {index:03d}"
                                values = ()
                                for name, table, cols in (("child",child,left),("parent",parent,right)):
                                    attempt = runner.run(f"SELECT {project(cols,h.qid)} INTO #{name} "
                                                         f"FROM {h.qid(ds)}.{h.qid(table)};", f"{label} stage {name}")
                                    if attempt.status != "pass":
                                        break
                                else:
                                    attempt = runner.run(relationship_query(left,right,True), f"{label} counts")
                                    if attempt.status == "pass":
                                        values, = attempt.rows
                                status = attempt.status if attempt.status != "pass" else (
                                    "pass" if tuple(values) == tuple(baseline) else "fail")
                                relations(dataset=ds,child=child,child_columns=", ".join(left),parent=parent,
                                          parent_columns=", ".join(right), **dict(zip(METRICS,values)),
                                          duckdb_orphans=baseline[3], status=status, seconds=f"{perf_counter()-started:.6f}")
                                restore()
                                runner.required("DROP TABLE IF EXISTS #child, #parent;", f"{label} drop staging", cleanup=True)
                            script = "\n".join(examples[ds]) + "\n"
                            h.ensure((GEN / f"{ds}-joins.sql").read_bytes() == script.encode(), f"Snippet drift: {ds}")
                            statements = [line.strip() for line in script.split(";") if line.strip()]
                            stage_count = len(EXAMPLES[ds][0])
                            h.ensure(len(statements) == stage_count + 2, f"Invalid statement count: {ds}")
                            failed_stage = False
                            for index, statement in enumerate(statements):
                                key = f"JOINS-{index+1:02d}"
                                if failed_stage and index >= stage_count:
                                    attempt = h.Result([],0,"fail","","Not run: a required staging statement failed")
                                else:
                                    attempt = runner.run(statement + ";", f"{ds} {key}")
                                if index < stage_count and attempt.status != "pass":
                                    failed_stage = True
                                    restore()
                                elif index >= stage_count and attempt.status == "pass":
                                    baseline = expected["examples"][ds]["results"][index-stage_count]
                                    actual = {"rows": len(attempt.rows), "sha256": h.hash_workload(attempt.rows)}
                                    attempt = h.with_check(attempt, actual==baseline, f"DuckDB {baseline}; PolyBase {actual}")
                                    save_json(OUT / f"{platform}-{ds}-{key}.json", {"expected":baseline,"actual":actual})
                                results(dataset=ds,size=size,table="*",format="parquet",snippet=key,status=attempt.status,
                                        error_number=attempt.number,message=attempt.message,seconds=f"{attempt.seconds:.6f}")
                        finally:
                            runner.required("IF @@TRANCOUNT > 0 ROLLBACK;", f"{ds} rollback", cleanup=True)
            finally:
                after = catalog()
                save_json(OUT / f"catalog-{platform}.json", {"version":list(version),"unchanged":before==after,
                                                            "before_count":len(before),"after_count":len(after)})
                h.ensure(before == after, f"{platform} catalog changed")
    print(f"{platform} suites finished; database catalog unchanged.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("prepare", "sqlserver"))
    args = parser.parse_args()
    meta = metadata()
    if args.mode == "prepare":
        prepare(meta)
    else:
        run("sqlserver", meta)


if __name__ == "__main__":
    main()
