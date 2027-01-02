"""Task 19's scoped entry point for the Task 17 PolyBase harness."""

import argparse
from contextlib import contextmanager
import csv
import hashlib
import json
import re
import subprocess
from time import perf_counter

import duckdb

import run_suite as h


ROOT = h.ROOT
DATA = ROOT / "data"
SMALL = ("tpch", "contoso", "wwi", "finance/small", "iot/small")
LARGE = ("finance", "iot")
ASCII_ONLY = r"[\x00-\x7F]"
ENC_UTF8 = "Latin1_General_100_CI_AS_SC_UTF8"
EXTRA_FIELDS = {
    "counts": "dataset,size,table,format,status,expected_rows,observed_rows,error_number,message,seconds",
    "encoding": "dataset,size,table,column,format,with_type,db_collation,status,expected_rows,observed_rows,"
                "non_ascii_values,non_ascii_mismatches,other_mismatches,error_number,message,seconds",
}


def manifest(ds, size):
    source = DATA / ds / size / "manifest.json"
    value = json.loads(source.read_bytes())
    h.ensure(value["all_ok"], f"{ds}/{size} is not validated on disk")
    return value


@contextmanager
def output(suite, platform, large=False):
    directory = (h.WORKLOAD if suite == "workloads" else h.POLYBASE) / "results" / "task19"
    directory.mkdir(exist_ok=True)
    basename = "polybase" if suite == "workloads" else suite
    path = directory / f"{basename}-{platform}{'-large' if large else ''}.csv"
    pending = path.with_suffix(".csv.partial")
    with pending.open("x", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=(h.SUITES | EXTRA_FIELDS)[suite].split(","))
        writer.writeheader()

        def write(**row):
            writer.writerow(row)
            stream.flush()

        yield write
    pending.replace(path)
    print(f"Saved {path}", flush=True)


def synth_entry(m):
    mapping = {"VARCHAR": "varchar(max)", "BIGINT": "bigint", "DATE": "date", "DOUBLE": "float",
               "TIMESTAMP": "datetime2(6)"}

    def sql_column(column):
        ty = column["type"]
        if ty.startswith("DECIMAL(") and re.fullmatch(r"DECIMAL\(\d+,\d+\)", ty):
            return {"name": column["column"], "type": ty.lower()}
        mapped = {"name": column["column"], "type": mapping[ty]}
        if ty == "VARCHAR":
            mapped["long"] = True
        return mapped

    return {"id": "synthea", "sizes": [{"id": "small"}], "tables": [
        {"name": t, "columns": [sql_column(c) for c in m["schema"][t]]} for t in m["tables"]
    ]}


def small_inputs():
    site, picked, validation = h.inputs(SMALL)
    m = manifest("synthea", "small")
    entry = synth_entry(m)
    site["datasets"].append(entry)
    picked["synthea"] = "small", entry["tables"]
    validation["synthea"] = m["validation"]
    for table in entry["tables"]:
        checks = validation["synthea"][table["name"]]
        for fmt in h.FORMATS:
            h.ensure(checks[fmt] == {"rows": checks["expected_rows"], "ok": True},
                     f"Unvalidated Synthea {table['name']}/{fmt}")
    return site, picked, validation


def site_snippets(site, picked):
    payload = json.dumps({
        "source": h.read(ROOT / "site" / "assets" / "app.js"), "data": site,
        "selections": [(ds, size) for ds, (size, _) in picked.items()],
    })
    proc = subprocess.run(["node", "-e", h.SITE_GENERATOR], input=payload, encoding="utf-8",
                          stdout=subprocess.PIPE, check=True, timeout=30)
    snippets = json.loads(proc.stdout)
    directory = h.POLYBASE / "generated" / "task19"
    directory.mkdir(parents=True, exist_ok=True)
    for ds, entry in snippets.items():
        parts = ["-- SQL Server setup:", entry["setup"]["sqlserver"], "GO",
                 "-- Azure SQL setup:", entry["setup"]["azuresql"], "GO"]
        for table, by_format in entry["queries"].items():
            for fmt, sql in by_format.items():
                parts.extend([f"-- {table}: {fmt}", sql, "GO"])
        parts.extend([entry["views"], entry["joins"]])
        (directory / f"{ds}-snippets.sql").write_text("\n".join(parts) + "\n", encoding="utf-8")
    return snippets


def local_relation(duck, ds, size, table):
    folder = DATA / ds / size / "parquet" / table
    files = sorted(str(f) for f in folder.glob("*.parquet"))
    h.ensure(files, f"No validated Parquet under {folder}")
    return duck.read_parquet(files)


def typed_small(runner, duck, picked, valid, write):
    wwi = manifest("wwi", "base")
    changed = set(wwi["content_checksums"])
    h.ensure(len(changed) == 10, "Expected the ten verified Task 18 WWI text tables")
    for ds in ("finance", "iot", "synthea", "wwi"):
        size, tables = picked[ds]
        selected = tables if ds != "wwi" else [t for t in tables if t["name"] in changed]
        print(f"typed: {ds}/{size}, {len(selected)} tables", flush=True)
        h.run_typed(runner, ds, size, selected, valid[ds], write, duck)
    tables = picked["wwi"][1]
    for table in tables:
        name, columns = table["name"], table["columns"]
        for column in columns:
            kind = h.column_kind(column["type"])
            if name in changed and kind == "binary":
                for fmt in ("csv", "json"):
                    exact_wwi(runner, duck, wwi, table, column, fmt, "binary_sha256_by_key", write)
            elif name in changed and column["type"].lower() == "bit":
                exact_wwi(runner, duck, wwi, table, column, "csv", "bit_value_by_key", write)
            elif column["name"].casefold() == "border":
                exact_wwi(runner, duck, wwi, table, column, "json", "border_length_by_key", write)


def hash_bytes(value):
    return None if value is None else hashlib.sha256(value).hexdigest()


def exact_wwi(runner, duck, m, table, column, fmt, metric, write):
    name = table["name"]
    columns = table["columns"]
    col = column["name"]
    keys = m["keys"][name]
    schema = [c for c in columns if c["name"] in {*keys, col}]
    ordinals = {c["name"]: i for i,c in enumerate(columns, 1)}
    relation = h.file_relation("wwi", "base", name, fmt, schema, ordinals)
    field, projection = h.qid(col), ",".join(map(h.qid, keys))
    expr = f"CONVERT(varchar(64), HASHBYTES('SHA2_256',{field}),2)" if metric.startswith("binary") else (
        f"LEN(CAST({field} AS nvarchar(max)) + N'x') - 1" if metric.startswith("border") else field
    )
    result = runner.run(f"SELECT {projection},{expr} FROM {relation};", f"wwi/{name}/{fmt} {metric}")
    expected = local_relation(duck, "wwi", "base", name).project(
        ",".join(map(h.dq, keys)) + "," + (f"LENGTH({h.dq(col)})" if metric.startswith("border") else h.dq(col))
    ).fetchall()
    before = {tuple(row[:-1]): hash_bytes(row[-1]) if metric.startswith("binary") else row[-1] for row in expected}
    after = {tuple(row[:-1]): row[-1].lower() if metric.startswith("binary") and row[-1] is not None
             else row[-1] for row in result.rows}
    missing = object()
    diff = sum(before.get(key, missing) != after.get(key, missing) for key in before.keys() | after.keys())
    shape_ok = len(result.rows) == len(after) == len(before) == len(expected)
    status = result.status if result.status != "pass" else "pass" if diff == 0 and shape_ok else "fail"
    write(dataset="wwi", table=name, format=fmt, column=col, type_used=column["type"], check=metric,
          duckdb_value=len(before), polybase_value=len(after), status=status,
          note=f"{result.seconds:.6f}s; differing keys={diff}; SQL {result.number}: {result.message}")


def choose_wwi_text(duck):
    wwi = manifest("wwi", "base")
    best = (0, "", "")
    for table, fields in wwi["schema"].items():
        columns = [c["column"] for c in fields if c["type"] == "VARCHAR"]
        if not columns or table not in wwi["keys"]:
            continue
        projection = ", ".join(f"coalesce(sum(length(regexp_replace({h.dq(c)}, '{ASCII_ONLY}', '', 'g'))),0)"
                               for c in columns)
        counts, = local_relation(duck,"wwi","base",table).aggregate(projection).fetchall()
        if sum(counts) > best[0]:
            best = (sum(counts), table, max(zip(counts, columns), key=lambda x: x[0])[1])
    h.ensure(best[0] > 0, "No keyed WWI table contains non-ASCII text")
    return best[1:]


def encoding_probes(runner, duck, picked, write):
    collation, = runner.required("SELECT CAST(DATABASEPROPERTYEX(DB_NAME(),'Collation') AS varchar(128));",
                                 "database collation")
    collation = collation[0]
    wwi_table, wwi_col = choose_wwi_text(duck)
    for ds, table, names in (("wwi", wwi_table, [wwi_col]), ("synthea", "patients", ["FIRST", "LAST"])):
        size, tables = picked[ds]
        cols = next(t["columns"] for t in tables if t["name"] == table)
        keys = manifest(ds, size)["keys"][table]
        ordinal = {c["name"]: i for i,c in enumerate(cols, 1)}
        local = local_relation(duck, ds, size, table)
        print(f"encoding: {ds}/{table} {', '.join(names)} ({collation})", flush=True)
        for name in names:
            source = local.project(",".join(map(h.dq, [*keys, name]))).fetchall()
            expected = {tuple(row[:-1]): row[-1] for row in source}
            non_ascii = {key for key, value in expected.items() if isinstance(value, str) and not value.isascii()}
            for typ in ("varchar(max)", "nvarchar(max)", f"varchar(max) COLLATE {ENC_UTF8}"):
                row = dict(dataset=ds,size=size,table=table,column=name,format="csv",with_type=typ,
                           db_collation=collation,expected_rows=len(source),non_ascii_values=len(non_ascii))
                if collation.upper().endswith("_UTF8"):
                    write(**row, status="skipped", message="Database collation is UTF-8; requested non-UTF-8 control absent")
                    continue
                fields = [c for c in cols if c["name"] in keys] + [{"name":name,"type":typ}]
                relation = h.file_relation(ds,size,table,"csv",fields,ordinal)
                select = ",".join(map(h.qid, keys)) + f",CONVERT(nvarchar(max),{h.qid(name)})"
                actual = runner.run(f"SELECT {select} FROM {relation};", f"encoding {ds}.{table}.{name}: {typ}")
                got = {tuple(r[:-1]): r[-1] for r in actual.rows}
                if actual.status != "pass":
                    write(**row,status=actual.status,error_number=actual.number,message=actual.message,
                          seconds=f"{actual.seconds:.6f}")
                    continue
                missing = object()
                mismatched = {key for key in expected.keys() | got.keys()
                              if expected.get(key,missing) != got.get(key,missing)}
                status = "pass" if not mismatched and len(source) == len(actual.rows) == len(got) else "fail"
                write(**row,status=status,observed_rows=len(actual.rows),non_ascii_mismatches=len(mismatched & non_ascii),
                      other_mismatches=len(mismatched - non_ascii),seconds=f"{actual.seconds:.6f}")


def large_setup(duck, picked):
    defaults = {ds: ("small", tables) for ds, (_,tables) in picked.items()}
    schema, views, queries = h.workload_inputs(defaults)
    for ds in picked:
        statements = views[ds]
        before, after = f"BULK '{ds}/small/parquet/", f"BULK '{ds}/large/parquet/"
        h.ensure(all(sql.count(before) == 1 for sql in statements[1:]), f"Ambiguous source path for {ds}")
        views[ds] = [sql.replace(before,after) for sql in statements]
    directory = h.WORKLOAD / "results" / "task19"
    directory.mkdir(exist_ok=True)
    cache = directory / "duckdb-large.json"
    sources = [h.WORKLOAD / "00-setup.sql"]
    for ds in picked:
        sources.extend((DATA/ds/"large"/"manifest.json",h.WORKLOAD/f"{ds}.sql",h.WORKLOAD/"duckdb"/f"{ds}.sql"))
    signature = {p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in sources}
    if cache.exists():
        saved = json.loads(cache.read_bytes())
        h.ensure(saved["inputs"] == signature, "Large DuckDB workload baseline inputs changed; preserve and rebuild it")
        for ds, cases in queries.items():
            result = saved["datasets"][ds]
            h.ensure(set(result) == {q for q,_,_ in cases}, f"Invalid large baseline for {ds}")
            queries[ds] = [(q,sql,result[q]) for q,sql,_ in cases]
        print(f"Using verified large DuckDB baseline {cache}", flush=True)
        return schema, views, queries
    league = {}
    duck.execute("SET threads=4")
    for ds, (_, tables) in picked.items():
        duck.execute(f"CREATE SCHEMA {h.dq(ds)}")
        for table in tables:
            name = table["name"]
            files = sorted(str(p) for p in (DATA/ds/"large"/"parquet"/name).glob("*.parquet"))
            h.ensure(files, f"Missing large Parquet for {ds}.{name}")
            path = "[" + ",".join("'" + p.replace("'", "''") + "'" for p in files) + "]"
            duck.execute(f"CREATE VIEW {h.dq(ds)}.{h.dq(name)} AS SELECT * FROM read_parquet({path})")
        text = h.read(h.WORKLOAD / "duckdb" / f"{ds}.sql")
        pieces = re.split(r"(?m)^-- (Q\d\d) \| [^\n]+\n", text)
        h.ensure(pieces[1::2] == [q for q, _, _ in queries[ds]], f"Large query IDs differ for {ds}")
        expected = {}
        for q, statement in zip(pieces[1::2],pieces[2::2],strict=True):
            started = perf_counter()
            rows = duck.execute(statement).fetchall()
            h.ensure(rows, f"Empty large DuckDB query {ds}/{q}")
            expected[q] = {"rows":len(rows),"sha256":h.hash_workload(rows),"seconds":round(perf_counter()-started,6)}
            print(f"DuckDB large {ds}/{q}: {len(rows)} rows; {expected[q]['seconds']:.3f}s", flush=True)
        league[ds] = expected
        queries[ds] = [(q,sql,expected[q]) for q,sql,_ in queries[ds]]
    pending = cache.with_suffix(".json.partial")
    with pending.open("x", encoding="utf-8") as file:
        json.dump({"inputs":signature,"datasets":league},file,indent=2)
    pending.replace(cache)
    return schema, views, queries


def large_counts(runner, datasets, write):
    for ds, m in datasets.items():
        for table, check in m["validation"].items():
            for fmt in ("parquet", "delta"):
                h.ensure(check[fmt] == {"rows":check["expected_rows"],"ok":True}, f"Invalid {ds}/{table}/{fmt}")
                result = runner.run(f"SELECT COUNT_BIG(*) FROM {h.file_relation(ds,'large',table,fmt)};",
                                    f"{ds}/large/{table}/{fmt} row count")
                got = result.rows[0][0] if result.rows else None
                status = result.status if result.status != "pass" else "pass" if got == check["expected_rows"] else "fail"
                write(dataset=ds,size="large",table=table,format=fmt,status=status,
                      expected_rows=check["expected_rows"],observed_rows=got,error_number=result.number,
                      message=result.message,seconds=f"{result.seconds:.6f}")
                print(f"{ds}/large {table}/{fmt}: {status} ({result.seconds:.2f}s)", flush=True)


def large_typed(runner, duck, picked, datasets, write):
    for ds, (_,tables) in picked.items():
        sizes = {t["name"]:sum(p.stat().st_size for p in (DATA/ds/"large"/"parquet"/t["name"]).glob("*.parquet"))
                 for t in tables}
        largest = sorted(tables,key=lambda t:(-sizes[t["name"]],t["name"]))[:2]
        for table in largest:
            name = table["name"]
            keys = set(datasets[ds]["keys"][name])
            cols = [c for c in table["columns"] if c["name"] in keys or h.column_kind(c["type"]) in {"number","float"}]
            local, checks = h.fingerprint(cols, False)
            (expected,) = local_relation(duck,ds,"large",name).aggregate(local).fetchall()
            sql, _ = h.fingerprint(cols, True)
            result = runner.run(f"SELECT {sql} FROM {h.file_relation(ds,'large',name,'parquet',cols)};",
                                f"{ds}/large/{name} projected typed fingerprint")
            for column, check, index, kind in checks:
                want = h.display(expected[index],kind)
                got = h.display(result.rows[0][index],kind) if result.rows else ""
                status = result.status if result.status != "pass" else "pass" if want == got else "fail"
                write(dataset=ds,table=name,format="parquet",column=column,type_used="explicit key/numeric",
                      check=check,polybase_value=got,duckdb_value=want,status=status,
                      note=f"{result.seconds:.6f}s; SQL {result.number}: {result.message}")
            print(f"{ds}/large {name}: projected typed read {result.status} ({result.seconds:.2f}s)", flush=True)


def run(platform, group, max_seconds=None, connection_factory=None, prepare_only=False, prepare_baseline=False):
    site,picked,valid = small_inputs()
    is_large = group != "small"
    snippets = None if is_large else site_snippets(site,picked)
    if is_large:
        picked = {d:("large",picked[d][1]) for d in LARGE}
        datasets = {ds:manifest(ds,"large") for ds in picked}
        for ds, m in datasets.items():
            h.ensure({t["name"] for t in picked[ds][1]} == set(m["tables"]), f"{ds}/large table list differs")
    if prepare_only:
        if prepare_baseline:
            with duckdb.connect() as duck:
                large_setup(duck,picked)
        print("Scope, site SQL and manifests validated without opening a SQL connection.", flush=True)
        return
    with duckdb.connect() as duck:
        work = (large_setup(duck,picked) if group == "large" else
                h.workload_inputs({ds:picked[ds] for ds in LARGE}) if group == "small" else None)
        with (connection_factory() if connection_factory else h.connect(platform)) as conn:
            runner = h.Runner(conn,600,max_seconds)
            with runner.watchdog():
                version = runner.required("SELECT DB_NAME(),CONVERT(varchar(32),SERVERPROPERTY('ProductVersion')), "
                                          "CONVERT(varchar(120),SERVERPROPERTY('Edition'));","platform version")
                print(f"{platform}/{group} {version}; watchdog every 10 minutes", flush=True)
                runner.required("SET NOCOUNT ON; SET XACT_ABORT OFF;","session settings")
                h.source(runner,"pd_abs",site["storage"]["abs"])
                if is_large:
                    with output("counts",platform,True) as write:
                        large_counts(runner,datasets,write)
                    if group == "counts":
                        return
                    with output("typed",platform,True) as write:
                        large_typed(runner,duck,picked,datasets,write)
                    runner.timeout = 1800
                else:
                    with output("snippets",platform) as write, h.snippet_source(runner,snippets,platform,site["storage"]["abs"]):
                        for ds,(size,_) in picked.items():
                            print(f"snippets: {ds}/{size}", flush=True)
                            h.run_snippets(runner,ds,size,snippets[ds],valid[ds],write)
                    with output("typed",platform) as write:
                        typed_small(runner,duck,picked,valid,write)
                    with output("encoding",platform) as write:
                        encoding_probes(runner,duck,picked,write)
                schema, views, cases = work
                with output("workloads",platform,is_large) as write:
                    for ds in LARGE:
                        h.run_workloads(runner,ds,schema,views[ds],cases[ds],write)
                print(f"Statement totals: {dict(runner.counts)}",flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform",required=True,choices=("sqlserver","azuresql"))
    parser.add_argument("--group",required=True,choices=("small","large","counts"))
    parser.add_argument("--prepare-only",action="store_true")
    parser.add_argument("--prepare-baseline",action="store_true",
                        help="Calculate large DuckDB workload answers with --group large --prepare-only")
    args = parser.parse_args()
    if args.platform == "azuresql" and not args.prepare_only:
        parser.error("Use the owner-approved Azure firewall and budget wrapper")
    if args.prepare_baseline and (not args.prepare_only or args.group != "large"):
        parser.error("--prepare-baseline requires --group large --prepare-only")
    run(args.platform,args.group,prepare_only=args.prepare_only,prepare_baseline=args.prepare_baseline)


if __name__ == "__main__":
    main()
