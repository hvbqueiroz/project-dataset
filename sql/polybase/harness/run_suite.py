import argparse
from collections import Counter, defaultdict
from contextlib import contextmanager, nullcontext
import csv
from dataclasses import dataclass
from datetime import date, datetime, time
from decimal import Decimal, localcontext
import hashlib
import json
from pathlib import Path
import re
import subprocess
from threading import Event, Thread
from time import perf_counter

import duckdb
import mssql_python


ROOT = Path(__file__).resolve().parents[3]
POLYBASE = ROOT / "sql" / "polybase"
WORKLOAD = ROOT / "sql" / "workloads"
FORMATS = ("parquet", "delta", "csv", "json")
JOIN_COUNTS = {"tpch": 600_572, "contoso": 2_349_091}
SUITES = {
    "snippets": "dataset,size,table,format,snippet,status,error_number,message,seconds",
    "typed": "dataset,table,format,column,type_used,check,polybase_value,duckdb_value,status,note",
    "workloads": "dataset,query,mode,status,seconds,staging_seconds,result_rows,hash_match,error",
}
LOCAL = (
    r"Server=localhost\SQLEXPRESS;Database=ProjectDatasetPolyBaseTest;"
    "Trusted_Connection=yes;Encrypt=yes;TrustServerCertificate=yes;"
)
AZURE = "Server=freesqlhs.database.windows.net;Database=freedb01;Encrypt=yes;TrustServerCertificate=no;"
GO = re.compile(r"(?mi)^[ \t]*GO[ \t]*$")
IDENT = re.compile(r"[A-Za-z_][A-Za-z_0-9]*")
CONVERSION_ERRORS = {245, 4863, 4864, 4866, 8114, 13612, 16507, 16560, 16561, 16562}
UTF8 = "Latin1_General_100_BIN2_UTF8"
WATCH_SECONDS = 600

# Read the same pure generator code as the website; do not load browser UI code.
SITE_GENERATOR = r"""
const vm = require('node:vm');
const input = JSON.parse(require('node:fs').readFileSync(0, 'utf8'));
const end = input.source.indexOf('  // ---- UI helpers ');
if (end < 0 || !input.source.startsWith('(function () {')) throw Error('Missing SQL generator boundary');
const result = vm.runInNewContext(
  'const window = { PD_DATA: ' + JSON.stringify(input.data) + ' };' +
  input.source.slice(0, end) + `
    const output = {};
    for (const [id, size] of ` + JSON.stringify(input.selections) + `) {
      const d = D.datasets.find(d => d.id === id);
      output[id] = {
        setup: {sqlserver: setupSql('sqlserver'), azuresql: setupSql('azuresql')},
        queries: Object.fromEntries(d.tables.map(t => [t.name,
          Object.fromEntries(FORMATS.map(fmt => [fmt, querySql(d, size, t, fmt)]))])),
        views: viewsSql(d, size),
        joins: (JOINS[id] || []).join('\\n')
      };
    }
    return JSON.stringify(output);
  })();`, {}, {
    timeout: 5000, contextCodeGeneration: {strings: false, wasm: false}
  });
process.stdout.write(result);
"""


def read(path):
    return path.read_text(encoding="utf-8-sig")


def qid(name):
    return "[" + name.replace("]", "]]") + "]"


def lit(value):
    return "N'" + value.replace("'", "''") + "'"


def dq(name):
    return '"' + name.replace('"', '""') + '"'


def batches(sql):
    return [batch for batch in GO.split(sql) if batch.strip()]


def ensure(condition, message):
    if not condition:
        raise ValueError(message)


def column_kind(sql_type):
    base = sql_type.lower().split("(")[0].split()[0]
    if base in {"int", "bigint", "smallint", "tinyint", "bit", "decimal", "numeric", "money", "smallmoney"}:
        return "number"
    if base in {"real", "float"}:
        return "float"
    if base in {"date", "datetime", "datetime2", "smalldatetime", "datetimeoffset", "time"}:
        return "temporal"
    if base in {"binary", "varbinary"}:
        return "binary"
    if base in {"char", "varchar", "nchar", "nvarchar"}:
        return "text"
    raise ValueError(f"Unsupported website type: {sql_type}")


def inputs(selections):
    raw = read(ROOT / "site" / "data" / "datasets.js")
    match = re.fullmatch(r"\s*(?://[^\n]*\n\s*)*window\.PD_DATA\s*=\s*(\{.*\})\s*;\s*", raw, re.S)
    ensure(match is not None, "datasets.js is not a window.PD_DATA JSON assignment")
    data = json.loads(match[1])
    by_id = {d["id"]: d for d in data["datasets"]}
    selected, manifests = {}, {}
    for selection in selections:
        ds, _, requested_size = selection.partition("/")
        ensure(ds in by_id and ds not in selected and IDENT.fullmatch(ds), f"Invalid or duplicate dataset: {ds}")
        sizes = [item["id"] for item in by_id[ds]["sizes"]]
        size = requested_size or sizes[0]
        ensure(size in sizes and re.fullmatch(r"[a-z0-9.]+", size) and size not in {".", ".."},
               f"{ds}/{size} is not a website size")
        selected[ds] = (size, by_id[ds]["tables"])
        manifest = json.loads(read(ROOT / "data" / ds / size / "manifest.json"))
        names = {t["name"] for t in selected[ds][1]}
        ensure(manifest["all_ok"] is True and names == set(manifest["tables"]),
               f"{ds}/{size}: website and validated manifest table lists differ")
        tables = manifest["validation"]
        ensure(names <= tables.keys(), f"{ds}/{size}: missing manifest counts")
        for table in selected[ds][1]:
            expected = tables[table["name"]]["expected_rows"]
            names = [c["name"] for c in table["columns"]]
            ensure(IDENT.fullmatch(table["name"]) and names and len(set(names)) == len(names)
                   and all(IDENT.fullmatch(c) for c in names), f"Invalid table or column in {table['name']}")
            ensure(all(tables[table["name"]][fmt] == {"rows": expected, "ok": True} for fmt in FORMATS),
                   f"{ds}/{size}/{table['name']}: manifest validation disagrees")
            for col in table["columns"]:
                ensure(re.fullmatch(r"[A-Za-z0-9]+(?:\((?:max|\d+)(?:,\s*\d+)?\))?", col["type"]),
                       f"Invalid website type: {col['type']}")
                column_kind(col["type"])
        manifests[ds] = tables
    return data, selected, manifests


def generate_snippets(data, selected):
    payload = json.dumps({
        "source": read(ROOT / "site" / "assets" / "app.js"),
        "data": data,
        "selections": [(ds, size) for ds, (size, _) in selected.items()],
    })
    proc = subprocess.run(["node", "-e", SITE_GENERATOR], input=payload, encoding="utf-8",
                          stdout=subprocess.PIPE, check=True, timeout=30)
    snippets = json.loads(proc.stdout)
    directory = POLYBASE / "generated"
    directory.mkdir(exist_ok=True)
    for ds, entry in snippets.items():
        parts = [
            "-- SQL Server setup (instance configuration requires sysadmin):",
            entry["setup"]["sqlserver"], "GO",
            "-- Azure SQL Database setup (alternative to SQL Server setup):",
            entry["setup"]["azuresql"], "GO",
        ]
        for table, by_format in entry["queries"].items():
            for fmt, sql in by_format.items():
                parts.extend([f"-- {table}: {fmt}", sql, "GO"])
        parts.extend(["-- Database views:", entry["views"]])
        if entry["joins"]:
            parts.extend(["-- Joins (same session as database views):", entry["joins"], "GO"])
        (directory / f"{ds}-snippets.sql").write_bytes(("\n".join(parts) + "\n").encode("utf-8"))
    return snippets


def connect(platform):
    if platform == "sqlserver":
        return mssql_python.connect(LOCAL, timeout=25, autocommit=True)

    from azure.identity import AzureCliCredential

    credential = AzureCliCredential()

    return mssql_python.connect(AZURE, token_provider=credential, timeout=25, autocommit=True)


@dataclass(frozen=True)
class Result:
    rows: list
    seconds: float
    status: str
    number: int | str = ""
    message: str = ""


class Runner:
    def __init__(self, conn, timeout, max_run_seconds=None):
        self.conn = conn
        self.timeout = timeout
        self.current = "initializing"
        self.started = perf_counter()
        self.counts = Counter()
        self.deadline = self.started + max_run_seconds if max_run_seconds is not None else None

    def run(self, sql, label, timeout=None, cleanup=False):
        timeout = self.timeout if timeout is None else timeout
        if self.deadline is not None and not cleanup and perf_counter() + timeout > self.deadline:
            raise RuntimeError(f"Budget stopped the suite before {label}; the full statement timeout would exceed the limit")
        self.conn.timeout = timeout
        self.current, self.started = label, perf_counter()
        cur = self.conn.cursor()
        try:
            cur.execute(sql)
            rows = cur.fetchall() if cur.description is not None else []
            result = Result(rows, perf_counter() - self.started, "pass")
        except mssql_python.Error as exc:
            expired = getattr(exc, "sqlstate", "") in {"HYT00", "HYT01"} or "timeout expired" in str(exc).lower()
            result = Result([], perf_counter() - self.started, "timeout" if expired else "fail",
                            getattr(exc, "native_error", None) or "", str(exc))
        finally:
            cur.close()
        self.counts[result.status] += 1
        return result

    def required(self, sql, label, cleanup=False):
        result = self.run(sql, label, cleanup=cleanup)
        if result.status != "pass":
            raise RuntimeError(f"{label}: {result.status} ({result.number}): {result.message}")
        return result.rows

    @contextmanager
    def transaction(self, label):
        owned = []
        self.required("BEGIN TRANSACTION;", f"{label} begin")
        try:
            yield owned
        finally:
            self.required("IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;", f"{label} rollback", cleanup=True)
            print(f"{label}: rolled back; created objects: {', '.join(owned) or 'none'}", flush=True)

    @contextmanager
    def watchdog(self):
        stopped = Event()

        def watch():
            while not stopped.wait(WATCH_SECONDS):
                counts = self.counts.copy()
                print(f"[{datetime.now().astimezone().isoformat(timespec='seconds')}] "
                      f"Watchdog: {self.current} ({perf_counter() - self.started:.0f}s); "
                      f"SQL statements {dict(counts)}", flush=True)

        worker = Thread(target=watch, name="polybase-watchdog")
        worker.start()
        try:
            yield
        finally:
            stopped.set()
            worker.join()


@contextmanager
def output(suite, platform):
    directory, name = (WORKLOAD / "results", "polybase") if suite == "workloads" else (POLYBASE / "results", suite)
    directory.mkdir(exist_ok=True)
    path = directory / f"{name}-{platform}.csv"
    pending = path.with_suffix(".csv.partial")
    with pending.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=SUITES[suite].split(","))
        writer.writeheader()

        def write(**row):
            writer.writerow(row)
            stream.flush()

        yield write
    pending.replace(path)
    print(f"Saved {path}", flush=True)


def view_in_schema(runner, ds, table):
    return bool(runner.required(
        f"SELECT OBJECT_ID({lit(qid(ds) + '.' + qid(table))}) WHERE "
        f"OBJECT_ID({lit(qid(ds) + '.' + qid(table))}) IS NOT NULL;",
        f"check {ds}.{table} ownership"))


def source(runner, name, location, owned=None, create_sql=None, cleanup=False):
    rows = runner.required(
        f"SELECT location, credential_id FROM sys.external_data_sources WHERE name={lit(name)};",
        f"check {name} source", cleanup=cleanup)
    if rows:
        ensure(rows[0][0] == location and rows[0][1] in (0, None),
               f"Existing {name} is not the expected anonymous Blob source")
    elif owned is not None and create_sql:
        runner.required(create_sql, f"create {name} source")
        owned.append(f"source:{name}")
    else:
        raise ValueError(f"Set up the anonymous {name} source at {location} before running")


def with_check(result, condition, message):
    if result.status == "pass" and not condition:
        return Result(result.rows, result.seconds, "fail", "", message)
    return result


def run_snippets(runner, ds, size, entry, counts, write):
    def record(result, snippet, table="", fmt=""):
        write(dataset=ds, size=size, table=table, format=fmt, snippet=snippet, status=result.status,
              error_number=result.number, message=result.message, seconds=f"{result.seconds:.6f}")

    for table, queries in entry["queries"].items():
        for fmt, sql in queries.items():
            actual = runner.run(sql, f"{ds} {table}/{fmt} sample")
            want = min(100, counts[table]["expected_rows"])
            record(with_check(actual, len(actual.rows) == want, f"Expected {want} rows, fetched {len(actual.rows)}"),
                   "querySql", table, fmt)

    views = batches(entry["views"])
    ensure(len(views) == 1 + len(entry["queries"]), f"Unexpected viewsSql batch count for {ds}")
    had_schema = runner.required(f"SELECT SCHEMA_ID({lit(ds)});", f"check {ds} schema")[0][0] is not None
    with runner.transaction(f"{ds} exact schema") as owned:
        schema = runner.run(views[0], f"{ds} exact CREATE SCHEMA")
        if schema.status == "pass":
            owned.append(f"schema:{ds}")
        record(schema, "viewsSql-schema")

    def schema_for_views(owned):
        if not had_schema:
            runner.required(views[0], f"{ds} schema for views")
            owned.append(f"schema:{ds}")

    def make_view(table, sql, owned):
        existed = view_in_schema(runner, ds, table)
        made = runner.run(sql, f"{ds} {table} create view")
        if made.status == "pass" and not existed:
            owned.append(f"view:{ds}.{table}")
        return made

    for table, sql in zip(entry["queries"], views[1:], strict=True):
        # A failed bulk read can roll back the transaction; isolate each exact view.
        with runner.transaction(f"{ds}.{table} snippet view") as owned:
            schema_for_views(owned)
            made = make_view(table, sql, owned)
            record(made, "viewsSql-create", table, "parquet")
            if made.status == "pass":
                actual = runner.run(f"SELECT TOP (100) * FROM {qid(ds)}.{qid(table)};", f"{ds} {table} sample view")
                want = min(100, counts[table]["expected_rows"])
                record(with_check(actual, len(actual.rows) == want, f"Expected {want} rows, fetched {len(actual.rows)}"),
                       "viewsSql-read", table, "parquet")
            else:
                record(Result([], 0, "fail", made.number, "View read not attempted: " + made.message),
                       "viewsSql-read", table, "parquet")

    if not entry["joins"]:
        return
    statements = re.split(r";(?=[ \t]*(?:\n|$))", entry["joins"])
    ensure(not statements[-1].strip(), f"Missing final statement terminator in {ds} joins")
    with runner.transaction(f"{ds} snippet joins") as owned:
        schema_for_views(owned)
        blocked = []
        for table, sql in zip(entry["queries"], views[1:], strict=True):
            made = make_view(table, sql, owned)
            if made.status != "pass":
                blocked.append((table, made))
                break
        for n, statement in enumerate(statements[:-1], 1):
            sql = statement + ";"
            staged = re.search(r"\bINTO (#\w+)\b", sql)
            if blocked:
                table, prior = blocked[0]
                record(Result([], 0, "fail", prior.number, f"Join not attempted after {table}: {prior.message}"),
                       f"JOINS-{n:02d}", staged[1] if staged else "", "parquet")
                continue
            actual = runner.run(sql, f"{ds} join statement {n}")
            if actual.status != "pass" and staged:
                blocked.append((staged[1], actual))
            if "COUNT_BIG(*) AS " in sql:
                want = JOIN_COUNTS[ds]
                got = actual.rows[0][0] if actual.rows else None
                actual = with_check(actual, got == want, f"Expected join count {want}, got {got}")
                if actual.status == "pass":
                    actual = Result(actual.rows, actual.seconds, "pass", "", f"Join count: {got}")
            elif "GROUP BY" in sql:
                actual = with_check(actual, bool(actual.rows), "Grouped join returned no rows")
            if staged and actual.status == "pass":
                owned.append(staged[1])
            record(actual, f"JOINS-{n:02d}", staged[1] if staged else "", "parquet")


@contextmanager
def snippet_source(runner, snippets, platform, location):
    if platform == "sqlserver":
        enabled, = runner.required("SELECT value_in_use FROM sys.configurations WHERE name = 'polybase enabled';",
                                   "check existing PolyBase setting")
        ensure(enabled[0] == 1, "Enable PolyBase first; the harness does not change instance settings")
    setup = batches(next(iter(snippets.values()))["setup"][platform])
    owned = []
    try:
        # Keep the alias outside the query transactions: bulk conversion can roll those back.
        source(runner, "ProjectDataset", location, owned, setup[-1])
        yield
    finally:
        if owned:
            source(runner, "ProjectDataset", location, cleanup=True)
            runner.required("DROP EXTERNAL DATA SOURCE [ProjectDataset];", "drop owned ProjectDataset alias", cleanup=True)
            print("Dropped the harness-owned ProjectDataset alias.", flush=True)


def file_relation(ds, size, table, fmt, columns=None, ordinals=None):
    suffix = {"csv": "*.csv", "json": "*.json", "parquet": "*.parquet", "delta": ""}[fmt]
    path = f"{ds}/{size}/{fmt}/{table}/{suffix}"
    options = [
        f"BULK '{path}'",
        "DATA_SOURCE = 'pd_abs'",
        f"FORMAT = '{'CSV' if fmt == 'json' else fmt.upper()}'",
    ]
    if fmt in {"csv", "json"}:
        options.extend(["ROWTERMINATOR = '0x0a'", "CODEPAGE = '65001'"])
    if fmt == "csv":
        options.extend(["FIRSTROW = 2", "FIELDTERMINATOR = ','"])
    if fmt == "json":
        options.extend(["FIELDTERMINATOR = '0x0b'", "FIELDQUOTE = '0x0b'"])
    relation = f"OPENROWSET({', '.join(options)})"
    if columns is None:
        return relation + " AS r"
    fields = [
        f"{qid(col['name'])} {col['type']}" + (f" '$.{col['name']}'" if fmt == "json" else "")
        + (f" {ordinals[col['name']]}" if fmt == "csv" and ordinals is not None else "")
        for col in columns
    ]
    if fmt == "json":
        return relation + " WITH (doc nvarchar(max)) AS r CROSS APPLY OPENJSON(r.doc) WITH (" + ", ".join(fields) + ") AS j"
    return relation + " WITH (" + ", ".join(fields) + ") AS r"


def fingerprint(columns, tsql, alias="r"):
    expressions = ["COUNT_BIG(*)" if tsql else "COUNT(*)"]
    checks = []
    for col in columns:
        name, kind = col["name"], column_kind(col["type"])
        c = qid(name) if tsql else dq(name)
        if tsql:
            c = alias + "." + c
        metrics = {"non_null_count": f"{'COUNT_BIG' if tsql else 'COUNT'}({c})"}
        if kind in {"number", "float"}:
            if tsql and col["type"].lower() == "bit":
                c = f"CONVERT(bit, {c})"
            scalar = f"CAST({c} AS DECIMAL(38,6))"
            order = c if kind == "float" else scalar
            metrics.update(min=f"MIN({order})", max=f"MAX({order})", sum=f"SUM({scalar})")
        elif kind == "temporal":
            metrics.update(min=f"MIN({c})", max=f"MAX({c})")
        elif kind == "text":
            order = f"{c} COLLATE {UTF8}" if tsql else c
            length = f"LEN(CAST({c} AS nvarchar(max)) COLLATE {UTF8} + N'x') - 1" if tsql else f"LENGTH({c})"
            metrics.update(total_characters=f"SUM(CAST({length} AS BIGINT))", min=f"MIN({order})", max=f"MAX({order})")
        else:
            length = "DATALENGTH" if tsql else "OCTET_LENGTH"
            metrics["total_bytes"] = f"SUM(CAST({length}({c}) AS BIGINT))"
        checks.append((name, "row_count", 0, "number"))
        for check, expression in metrics.items():
            checks.append((name, check, len(expressions), kind if check in {"min", "max", "sum"} else "number"))
            expressions.append(expression)
    return ",\n".join(expressions), checks


def display(value, kind):
    if value is None:
        return "null"
    if kind in {"float", "number"}:
        n = Decimal(int(value) if isinstance(value, bool) else str(value))
        if kind == "float" and n and n.is_finite():
            with localcontext() as context:
                context.prec = 9
                n = +n
        return decimal_text(n)
    if isinstance(value, (date, datetime, time)):
        text = value.isoformat()
        return text.rstrip("0").rstrip(".") if "." in text else text
    return json.dumps(value, ensure_ascii=False) if isinstance(value, str) else str(value)


def utf8_variant(col, fmt):
    alt = dict(col)
    sql_type = alt["type"].lower()
    if col["name"].casefold() == "border" and sql_type == "varchar(8000)":
        sql_type = "varchar(max)"
    if sql_type.startswith(("varchar(", "char(")):
        sql_type = ("nvarchar(max)" if fmt == "json" else sql_type + f" COLLATE {UTF8}")
    if fmt == "csv" and sql_type == "bit":
        sql_type = "varchar(5)"
    alt["type"] = sql_type
    return alt


def run_typed(runner, ds, size, tables, counts, write, duck):
    for table in tables:
        name = table["name"]
        cols = table["columns"]
        local = ROOT / "data" / ds / size / "parquet" / name
        files = sorted(str(f) for f in local.glob("*.parquet"))
        ensure(files, f"No local Parquet files under {local}")
        duck_projection, checks = fingerprint(cols, False)
        prq = duck.read_parquet(files)
        ensure(prq.columns == [c["name"] for c in cols], f"{ds}/{name}: site and Parquet schema disagree")
        expected, = prq.aggregate(duck_projection).fetchall()
        ensure(expected[0] == counts[name]["expected_rows"], f"{ds}/{name}: local row count differs from manifest")
        reference = {(c, check): display(expected[i], kind) for c, check, i, kind in checks}
        ordinals = {c["name"]: i for i, c in enumerate(cols, 1)}
        for fmt in FORMATS:
            explicit = {c["name"]: c["type"] for c in cols}

            def compare(result, mode, types, measured=checks):
                different = set()
                if result.status != "pass":
                    for column, check, _, _ in measured:
                        different.add(column)
                        write(dataset=ds, table=name, format=fmt, column=column,
                              type_used=f"{mode}: {types.get(column, 'unavailable')}", check=check,
                              duckdb_value=reference[column, check], status=result.status,
                              note=f"{result.seconds:.6f}s; SQL {result.number or 'unavailable'}: {result.message}")
                    return different
                ensure(len(result.rows) == 1 and len(result.rows[0]) == 1 + max(x[2] for x in measured),
                       "Fingerprint result shape changed")
                for column, check, index, kind in measured:
                    actual = display(result.rows[0][index], kind)
                    want = reference[column, check]
                    note = f"{result.seconds:.6f}s"
                    if result.message:
                        note += "; " + result.message
                    if actual != want:
                        different.add(column)
                        if column_kind(explicit[column]) == "binary" and fmt in {"csv", "json"}:
                            note += "; likely CSV/JSON binary serialization (Task 18)"
                        elif kind == "text":
                            note += "; likely collation, text encoding, or NULL/empty-string handling"
                        elif column.casefold() == "border":
                            note += "; check WWI Border width (varchar(max))"
                        else:
                            note += "; compare format serialization and SQL type conversion"
                    write(dataset=ds, table=name, format=fmt, column=column, type_used=f"{mode}: {types[column]}",
                          check=check, polybase_value=actual, duckdb_value=want,
                          status="pass" if actual == want else "fail", note=note)
                return different

            def query(schema, mode, measured=cols):
                relation = file_relation(ds, size, name, fmt, schema, ordinals if measured is not cols else None)
                select, _ = fingerprint(measured, True, "j" if fmt == "json" else "r")
                sql = f"SELECT {select} FROM {relation};"
                label = f"{ds} {name}/{fmt} {mode} fingerprint"
                original = runner.run(sql, label)
                if original.number != 8153:
                    return original
                # The driver can report aggregate NULL warnings instead of later conversion errors.
                runner.required("SET ARITHABORT ON; SET ANSI_WARNINGS OFF;", "typed aggregate diagnostic settings")
                try:
                    retried = runner.run(sql, label + " after NULL aggregate warning")
                finally:
                    runner.required("SET ANSI_WARNINGS ON; SET ARITHABORT OFF;", "restore diagnostic settings", cleanup=True)
                message = "retried without NULL aggregate warning 8153"
                if retried.message:
                    message += "; " + retried.message
                return Result(retried.rows, original.seconds + retried.seconds, retried.status, retried.number, message)

            original = query(cols, "explicit")
            differing = compare(original, "explicit", explicit)
            if fmt in {"parquet", "delta"}:
                relation = file_relation(ds, size, name, fmt)
                describe = runner.run(
                    "SELECT name, system_type_name, error_number, error_message FROM "
                    f"sys.dm_exec_describe_first_result_set({lit('SELECT * FROM ' + relation)}, NULL, 0);",
                    f"{ds} {name}/{fmt} inferred types")
                if describe.status != "pass":
                    compare(describe, "inferred", {})
                elif describe.rows and describe.rows[0][2] is not None:
                    _, _, number, message = describe.rows[0]
                    compare(Result([], describe.seconds, "fail", number, message), "inferred", {})
                else:
                    types = {c: t for c, t, _, _ in describe.rows}
                    missing = explicit.keys() - types.keys()
                    if missing:
                        compare(Result([], describe.seconds, "fail", "", f"Missing inferred columns: {sorted(missing)}"),
                                "inferred", types)
                    else:
                        compare(query(None, "inferred"), "inferred", types)

            # Keep original failures; only change candidate columns, not unrelated field types.
            if original.status == "pass" or original.number in CONVERSION_ERRORS:
                alt = [utf8_variant(c, fmt) if c["name"] in differing else c for c in cols]
                alternate = original
                if alt != cols:
                    alternate = query(alt, "alternate")
                    compare(alternate, "alternate", {c["name"]: c["type"] for c in alt})
                binary = [c for c in cols if column_kind(c["type"]) == "binary"]
                if fmt in {"csv", "json"} and alternate.number in CONVERSION_ERRORS and binary:
                    other = [c for c in cols if c not in binary]
                    projected = [c for c in alt if c["name"] in {o["name"] for o in other}]
                    if projected:
                        _, measured = fingerprint(other, True)
                        compare(query(projected, "nonbinary", other), "nonbinary",
                                {c["name"]: c["type"] for c in projected}, measured)
                    for col in binary:
                        _, measured = fingerprint([col], True)
                        compare(query([col], "binary-only", [col]), "binary-only", {col["name"]: col["type"]}, measured)


def decimal_text(n):
    text = format(n if n else Decimal(0), "f")
    return text.rstrip("0").rstrip(".") if "." in text else text


def hash_workload(rows):
    def normalize(value):
        if value is None or isinstance(value, str):
            return value
        if isinstance(value, (date, datetime)):
            return ["timestamp" if isinstance(value, datetime) else "date", value.isoformat()]
        if isinstance(value, (Decimal, int, float)):
            return ["number", decimal_text(Decimal(int(value) if isinstance(value, bool) else str(value)))]
        raise TypeError(f"Unexpected workload result type: {type(value).__name__}")

    counts = Counter(json.dumps([normalize(v) for v in row], ensure_ascii=True) for row in rows)
    return hashlib.sha256(json.dumps(sorted(counts.items()), ensure_ascii=True).encode("ascii")).hexdigest()


def workload_inputs(datasets):
    setup = batches(read(WORKLOAD / "00-setup.sql"))
    sections, queries = defaultdict(list), {}
    ds = ""
    for sql in setup:
        header = re.search(r"IF SCHEMA_ID\(N'(\w+)'\) IS NULL", sql)
        if header:
            ds = header[1]
        if ds and "DECLARE @include_" not in sql:
            sections[ds].append(sql)
    with (WORKLOAD / "results" / "duckdb.csv").open(encoding="utf-8", newline="") as stream:
        baseline = {(r["dataset"], r["query"]): r for r in csv.DictReader(stream)}
    for ds, (size, _) in datasets.items():
        text = read(WORKLOAD / f"{ds}.sql")
        parts = re.split(r"(?m)^-- (Q\d\d) \| [^\n]+\n", text)
        ensure(not parts[0].strip() and parts[1::2] == [f"Q{i:02d}" for i in range(1, 9)],
               f"Expected exactly eight labeled queries in {ds}.sql")
        queries[ds] = []
        for key, sql in zip(parts[1::2], parts[2::2], strict=True):
            answer = baseline[ds, key]
            ensure(answer["status"] == "PASS" and re.fullmatch(r"[a-f0-9]{64}", answer["sha256"]),
                   f"Missing verified DuckDB baseline for {ds}/{key}")
            queries[ds].append((key, sql, answer))
        prefix = f"BULK '{ds}/{size}/parquet/"
        ensure(sections[ds] and all(re.search(rf"\[{ds}\]\.\[\w+\]", sql) and "DATA_SOURCE = 'pd_abs'" in sql and prefix in sql
                                    for sql in sections[ds][1:]), f"Unexpected setup SQL in {ds} section")
    return setup[0], sections, queries


NON_IDENTIFIER = re.compile(r"'(?:''|[^'])*'|--[^\n]*|/\*[\s\S]*?\*/")
KEYWORDS = {"on", "join", "left", "right", "inner", "full", "cross", "where", "group", "order", "having", "union"}


def stage_plan(ds, sql, columns):
    scan = NON_IDENTIFIER.sub(lambda m: " " * len(m[0]), sql)
    ensure(not re.search(r"\bSELECT\s+(?:TOP\s*\(\d+\)\s+)?(?:\w+\.)?\*", scan, re.I),
           "Cannot project a workload with SELECT *")
    references = list(re.finditer(rf"\b(?:FROM|JOIN)\s+({re.escape(ds)}\.(\w+))\b(?:\s+(?:AS\s+)?(\w+))?", scan, re.I))
    ensure(references, "Workload has no dataset views to stage")
    remaining = list(scan)
    aliases = defaultdict(set)
    for m in references:
        table = m[2].lower()
        alias = m[3] if m[3] and m[3].lower() not in KEYWORDS else table
        aliases[table].add(alias.lower())
        end = m.end(3) if alias == m[3] else m.end(1)
        remaining[m.start(1):end] = " " * (end - m.start(1))
    expression = "".join(remaining)
    qualified = defaultdict(set)
    for m in re.finditer(r"\b(\w+)\.(\w+)\b", expression):
        qualified[m[1].lower()].add(m[2].lower())
    expression = re.sub(r"\b\w+\.\w+\b|\bAS\s+\w+", " ", expression, flags=re.I)
    unqualified = {x.lower() for x in IDENT.findall(expression)}
    projections = {}
    for table, qualifiers in aliases.items():
        used = unqualified.union(*(qualified[a] for a in qualifiers))
        projections[table] = [c for c in columns[table] if c.lower() in used]
        ensure(projections[table], f"No projected columns found for {ds}.{table}")
    for m in reversed(references):
        sql = sql[:m.start(1)] + f"#pd17_{m[2].lower()}" + sql[m.end(1):]
    return sql, projections


def run_workloads(runner, ds, schema_check, setup, cases, write):
    def record(key, mode, result, baseline, staging_seconds="", rows_read=True):
        matches = ""
        if result.status == "pass":
            digest = hash_workload(result.rows)
            matches = len(result.rows) == int(baseline["rows"]) and digest == baseline["sha256"]
            result = with_check(result, matches, f"DuckDB rows/hash {baseline['rows']}/{baseline['sha256']}, "
                                f"PolyBase {len(result.rows)}/{digest}")
        prefix = f"{result.number}: " if result.number else ""
        write(dataset=ds, query=key, mode=mode, status=result.status, seconds=f"{result.seconds:.6f}" if rows_read else "",
              staging_seconds=staging_seconds, result_rows=len(result.rows) if matches != "" else "",
              hash_match=str(matches).lower() if matches != "" else "", error=prefix + result.message)
        return result

    runner.required(schema_check, "workload source check")
    with runner.transaction(f"{ds} workload setup") as owned:
        def prepare_views():
            existed = runner.required(f"SELECT SCHEMA_ID({lit(ds)});", f"check {ds} schema")[0][0] is not None
            runner.required(setup[0], f"workload schema {ds}")
            if not existed:
                owned.append(f"schema:{ds}")
            for statement in setup[1:]:
                table = re.search(r"(?i)CREATE OR ALTER VIEW \[\w+\]\.\[(\w+)\]", statement)
                ensure(table is not None, f"Unsupported workload setup statement in {ds}")
                existed = view_in_schema(runner, ds, table[1])
                runner.required(statement, f"workload view {ds}.{table[1]}")
                if not existed:
                    owned.append(f"view:{ds}.{table[1]}")

        def recover_views():
            state = runner.required("SELECT XACT_STATE();", f"{ds} check workload transaction")[0][0]
            if state != 1:
                runner.required("IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;", f"{ds} recover workload rollback")
                print(f"{ds}: recovered rolled back workload transaction ({state})", flush=True)
                owned.clear()
                runner.required("BEGIN TRANSACTION;", f"{ds} recover workload transaction")
                prepare_views()

        prepare_views()
        columns = defaultdict(list)
        for table, column in runner.required(
            "SELECT v.name, c.name FROM sys.views AS v JOIN sys.columns AS c ON c.object_id = v.object_id "
            f"WHERE v.schema_id = SCHEMA_ID({lit(ds)}) ORDER BY v.name,c.column_id;", f"{ds} workload columns"
        ):
            columns[table.lower()].append(column)
        for key, sql, baseline in cases:
            direct = runner.run(sql, f"{ds}/{key} direct workload")
            direct = record(key, "direct", direct, baseline)
            print(f"{ds}/{key} direct {direct.status} ({direct.seconds:.2f}s)", flush=True)
            if direct.status == "pass":
                continue
            recover_views()
            staged, projections = stage_plan(ds, sql, columns)
            started = perf_counter()
            temps = []
            try:
                for table, names in projections.items():
                    temp = f"#pd17_{table}"
                    temps.append(temp)
                    result = runner.run(
                        f"SELECT {', '.join(map(qid, names))} INTO {temp} FROM {qid(ds)}.{qid(table)};",
                        f"{ds}/{key} stage {table}")
                    if result.status != "pass":
                        record(key, "staged", result, baseline, f"{perf_counter() - started:.6f}", rows_read=False)
                        break
                else:
                    elapsed = perf_counter() - started
                    result = runner.run(staged, f"{ds}/{key} staged workload")
                    result = record(key, "staged", result, baseline, f"{elapsed:.6f}")
                    print(f"{ds}/{key} staged {result.status} ({elapsed:.2f}s + {result.seconds:.2f}s)", flush=True)
            finally:
                state = runner.required("SELECT XACT_STATE();", f"{ds} check staged cleanup transaction", cleanup=True)[0][0]
                if state == -1:
                    runner.required("ROLLBACK TRANSACTION;", f"{ds} roll back failed staging", cleanup=True)
                    owned.clear()
                else:
                    for temp in reversed(temps):
                        runner.required(f"DROP TABLE IF EXISTS {temp};", f"drop owned {temp}", cleanup=True)
            recover_views()


def main(argv=None, connection_factory=None):
    parser = argparse.ArgumentParser(description="Test website SQL, typed values, and workload parity against public Blob.")
    parser.add_argument("--platform", required=True, choices=("sqlserver", "azuresql"))
    parser.add_argument("--datasets", default="tpch,contoso,wwi", help="Comma-separated datasets or dataset/size pairs")
    parser.add_argument("--suites", default="snippets,typed,workloads")
    parser.add_argument("--timeout-seconds", type=int, default=600)
    parser.add_argument("--max-run-seconds", type=int, help="Stop before a full statement timeout would exceed this budget")
    parser.add_argument("--prepare-only", action="store_true", help="Validate inputs and generate site SQL without SQL access")
    args = parser.parse_args(argv)
    suites = args.suites.split(",")
    if args.timeout_seconds < 1 or len(suites) != len(set(suites)) or not set(suites) <= SUITES.keys():
        parser.error("Provide a positive timeout and distinct suites from snippets,typed,workloads")
    if args.max_run_seconds is not None and args.max_run_seconds <= args.timeout_seconds:
        parser.error("--max-run-seconds must exceed --timeout-seconds")
    data, selected, manifests = inputs(args.datasets.split(","))
    snippets = generate_snippets(data, selected) if "snippets" in suites else {}
    work = workload_inputs(selected) if "workloads" in suites else None
    if args.prepare_only:
        print(f"Validated {', '.join(f'{ds}/{x[0]}' for ds, x in selected.items())}; no SQL connection opened.")
        return
    with (connection_factory() if connection_factory else connect(args.platform)) as conn, duckdb.connect() as duck:
        runner = Runner(conn, args.timeout_seconds, args.max_run_seconds)
        with runner.watchdog():
            version = runner.required(
                "SELECT DB_NAME(), CONVERT(varchar(32), SERVERPROPERTY('ProductVersion')), "
                "CONVERT(varchar(120), SERVERPROPERTY('Edition'));", "database version")
            print(f"{args.platform}: {version}; DuckDB {duckdb.__version__}; "
                  f"mssql-python {mssql_python.__version__}; watchdog every 10 minutes", flush=True)
            runner.required("SET NOCOUNT ON; SET XACT_ABORT OFF;", "session settings")
            source(runner, "pd_abs", data["storage"]["abs"])
            for suite in suites:
                guard = (snippet_source(runner, snippets, args.platform, data["storage"]["abs"])
                         if suite == "snippets" else nullcontext())
                with output(suite, args.platform) as write, guard:
                    for ds, (size, tables) in selected.items():
                        print(f"{args.platform} {suite}: {ds}/{size}", flush=True)
                        if suite == "snippets":
                            run_snippets(runner, ds, size, snippets[ds], manifests[ds], write)
                        elif suite == "typed":
                            run_typed(runner, ds, size, tables, manifests[ds], write, duck)
                        else:
                            check, setup, queries = work
                            run_workloads(runner, ds, check, setup[ds], queries[ds], write)
            print(f"Statement totals: {dict(runner.counts)}", flush=True)


if __name__ == "__main__":
    main()
