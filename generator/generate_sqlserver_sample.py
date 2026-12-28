"""Export Microsoft and classic SQL Server sample databases to CSV, Parquet, JSON, Delta and Iceberg.

Each sample is loaded into a local SQL Server (restore a .bak, or run the official
install script), every user table is read with Microsoft's mssql-python driver, and
the tables are exported with export_common.publish(). Primary and foreign keys are
read from the catalog and written to manifest.json as `keys` and `relationships`.

Layout: <out>/<sample>/base/<format>/<schema>_<table>/...  plus manifest.json
(tables in `dbo` drop the schema prefix).

Usage:
    python generate_sqlserver_sample.py --sample northwind --server "localhost\\SQLEXPRESS" --out .\\data

Safety: restored samples use a `PD_src_` database name. Script-based samples create
their own fixed database name (Northwind, pubs, Chinook, sakila); the script stops if
that database already exists. Databases created here are dropped after the export
unless --keep-source is given.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import tempfile
import urllib.request
from pathlib import Path

import duckdb
import mssql_python
import pyarrow as pa

from export_common import FORMATS, publish

MS = "https://github.com/Microsoft/sql-server-samples/releases/download"
RAW_MS = "https://raw.githubusercontent.com/microsoft/sql-server-samples/master/samples/databases"
SAMPLES = {
    "wwi": {
        "kind": "restore", "db": "PD_src_WideWorldImporters",
        "urls": [f"{MS}/wide-world-importers-v1.0/WideWorldImporters-Full.bak"],
        "title": "Wide World Importers (OLTP)",
        "license": "MIT, Copyright (c) Microsoft Corporation. https://github.com/microsoft/sql-server-samples",
    },
    "adventureworks": {
        "kind": "restore", "db": "PD_src_AdventureWorks2022",
        "urls": [f"{MS}/adventureworks/AdventureWorks2022.bak"],
        "title": "AdventureWorks 2022 (OLTP)",
        "license": "MIT, Copyright (c) Microsoft Corporation. https://github.com/microsoft/sql-server-samples",
    },
    "northwind": {
        "kind": "script", "db": "Northwind", "create_db": True,
        "urls": [f"{RAW_MS}/northwind-pubs/instnwnd.sql"],
        "title": "Northwind",
        "license": "MIT, Copyright (c) Microsoft Corporation. Script header: Copyright Microsoft, Inc. 1994 - 2000.",
    },
    "pubs": {
        "kind": "script", "db": "pubs", "create_db": False,
        "urls": [f"{RAW_MS}/northwind-pubs/instpubs.sql"],
        "title": "pubs",
        "license": "MIT, Copyright (c) Microsoft Corporation. Script header: Copyright Microsoft, Inc. 1994 - 2000.",
    },
    "chinook": {
        "kind": "script", "db": "Chinook", "create_db": False,
        "urls": ["https://github.com/lerocha/chinook-database/releases/download/v1.4.5/Chinook_SqlServer.sql"],
        "title": "Chinook 1.4.5",
        "license": "MIT, Copyright (c) 2008-2024 Luis Rocha. https://github.com/lerocha/chinook-database",
    },
    "sakila": {
        "kind": "script", "db": "sakila", "create_db": False,
        "urls": [
            "https://raw.githubusercontent.com/jOOQ/sakila/main/sql-server-sakila-db/sql-server-sakila-schema.sql",
            "https://raw.githubusercontent.com/jOOQ/sakila/main/sql-server-sakila-db/sql-server-sakila-insert-data.sql",
        ],
        "title": "Sakila (SQL Server port by jOOQ)",
        "license": "BSD. Sakila Copyright (c) 2006, 2024, Oracle and/or its affiliates; SQL Server port https://github.com/jOOQ/sakila (BSD-2-Clause).",
    },
}

# SQL Server type -> (SELECT expression, Arrow type). Types Delta or PolyBase handle
# poorly are converted to text: time, datetimeoffset, uniqueidentifier, xml,
# sql_variant and CLR types (geography, geometry, hierarchyid).
_TEXT_EXPR = {
    "time": "CONVERT(varchar(16), {c}, 114)",
    "datetimeoffset": "CONVERT(varchar(34), {c}, 127)",
    "uniqueidentifier": "CONVERT(char(36), {c})",
    "xml": "CONVERT(nvarchar(max), {c})",
    "sql_variant": "CONVERT(nvarchar(4000), {c})",
    "geography": "{c}.STAsText()",
    "geometry": "{c}.STAsText()",
    "hierarchyid": "{c}.ToString()",
}


_ARROW = {
    "bit": pa.bool_(), "tinyint": pa.int16(), "smallint": pa.int16(), "int": pa.int32(),
    "bigint": pa.int64(), "real": pa.float32(), "float": pa.float64(),
    "money": pa.decimal128(19, 4), "smallmoney": pa.decimal128(10, 4),
    "date": pa.date32(), "datetime": pa.timestamp("us"), "datetime2": pa.timestamp("us"),
    "smalldatetime": pa.timestamp("us"),
    "binary": pa.binary(), "varbinary": pa.binary(), "image": pa.binary(), "timestamp": pa.binary(),
}


def arrow_type(t: str, precision: int, scale: int) -> pa.DataType:
    if t in _TEXT_EXPR or t in ("char", "varchar", "nchar", "nvarchar", "text", "ntext", "sysname"):
        return pa.string()
    if t in ("decimal", "numeric"):
        return pa.decimal128(precision, scale)
    if t in _ARROW:
        return _ARROW[t]
    raise ValueError(f"Unmapped SQL Server type: {t}")


def safe_name(name: str) -> str:
    """Delta and Parquet reject some characters in column names."""
    return re.sub(r"[ ,;{}()\n\t=]+", "_", name).strip("_")


def folder_name(schema: str, table: str) -> str:
    base = table if schema.lower() == "dbo" else f"{schema}_{table}"
    return safe_name(base).lower()


def conn_str(server: str, db: str) -> str:
    return f"Server={server};Database={db};Trusted_Connection=yes;Encrypt=yes;TrustServerCertificate=yes"


def run(cur, sql: str, params=()) -> list:
    cur.execute(sql, params)
    rows = cur.fetchall() if cur.description else []
    while cur.nextset():
        pass
    return rows


def download(urls: list[str], cache: Path) -> list[Path]:
    cache.mkdir(parents=True, exist_ok=True)
    files = []
    for u in urls:
        f = cache / u.rsplit("/", 1)[-1]
        if not f.exists():
            tmp = f.with_suffix(f.suffix + ".part")
            urllib.request.urlretrieve(u, tmp)
            tmp.rename(f)
        files.append(f)
    return files


def load_source(spec: dict, files: list[Path], server: str) -> None:
    with mssql_python.connect(conn_str(server, "master"), autocommit=True) as con:
        cur = con.cursor()
        if run(cur, "SELECT DB_ID(?)", (spec["db"],))[0][0] is not None:
            raise SystemExit(
                f"Database [{spec['db']}] already exists on {server}. It is not ours to replace: "
                "ask the owner, or drop it first if it's a leftover from this script."
            )
        if spec["kind"] == "restore":
            bak = str(files[0].resolve()).replace("'", "''")
            data_dir = run(cur, "SELECT CONVERT(nvarchar(400), SERVERPROPERTY('InstanceDefaultDataPath'))")[0][0]
            log_dir = run(cur, "SELECT CONVERT(nvarchar(400), SERVERPROPERTY('InstanceDefaultLogPath'))")[0][0]
            filelist = run(cur, f"RESTORE FILELISTONLY FROM DISK = N'{bak}'")
            moves = []
            for i, f in enumerate(filelist):
                logical, ftype = f[0], f[2]
                target_dir = log_dir if ftype == "L" else data_dir
                ext = {"L": ".ldf", "S": "_fs"}.get(ftype, ".mdf" if i == 0 else ".ndf")
                moves.append(f"MOVE N'{logical}' TO N'{target_dir}{spec['db']}_{i}{ext}'")
            run(cur, f"RESTORE DATABASE [{spec['db']}] FROM DISK = N'{bak}' WITH {', '.join(moves)}, RECOVERY")
            return
        if spec["create_db"]:
            run(cur, f"CREATE DATABASE [{spec['db']}]")
    db_arg = ["-d", spec["db"]] if spec["create_db"] else []
    for f in files:
        # sqlcmd handles GO batches, raiserror and USE the way the official scripts expect.
        subprocess.run(["sqlcmd", "-S", server, "-E", "-C", "-b", "-I", *db_arg, "-i", str(f)], check=True)


def drop_source(db: str, server: str) -> None:
    with mssql_python.connect(conn_str(server, "master"), autocommit=True) as con:
        cur = con.cursor()
        run(cur, f"IF DB_ID(?) IS NOT NULL BEGIN ALTER DATABASE [{db}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [{db}]; END", (db,))


TABLES_SQL = """
SELECT s.name, t.name, t.object_id
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE t.is_ms_shipped = 0 AND t.temporal_type <> 1   -- skip system-versioned history tables
ORDER BY s.name, t.name"""

COLUMNS_SQL = """
SELECT c.name, CASE WHEN ut.is_assembly_type = 1 THEN ut.name ELSE TYPE_NAME(c.system_type_id) END,
       c.precision, c.scale
FROM sys.columns c JOIN sys.types ut ON ut.user_type_id = c.user_type_id
WHERE c.object_id = ? ORDER BY c.column_id"""

PK_SQL = """
SELECT s.name, t.name, c.name
FROM sys.indexes i
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
JOIN sys.tables t ON t.object_id = i.object_id JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE i.is_primary_key = 1 ORDER BY s.name, t.name, ic.key_ordinal"""

FK_SQL = """
SELECT fk.name, SCHEMA_NAME(tp.schema_id), tp.name, cp.name, SCHEMA_NAME(tr.schema_id), tr.name, cr.name
FROM sys.foreign_keys fk
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN sys.tables tp ON tp.object_id = fkc.parent_object_id
JOIN sys.columns cp ON cp.object_id = fkc.parent_object_id AND cp.column_id = fkc.parent_column_id
JOIN sys.tables tr ON tr.object_id = fkc.referenced_object_id
JOIN sys.columns cr ON cr.object_id = fkc.referenced_object_id AND cr.column_id = fkc.referenced_column_id
ORDER BY fk.name, fkc.constraint_column_id"""


def read_tables(server: str, db: str) -> tuple[dict[str, pa.Table], dict, list]:
    tables: dict[str, pa.Table] = {}
    sources: dict[str, str] = {}
    renamed: dict = {}
    with mssql_python.connect(conn_str(server, db)) as con:
        cur = con.cursor()
        for schema, table, oid in run(cur, TABLES_SQL):
            name = folder_name(schema, table)
            if name in tables:
                raise ValueError(f"Two tables map to the folder name {name}")
            cols = run(cur, COLUMNS_SQL, (oid,))
            exprs, fields = [], []
            for col, typ, prec, scale in cols:
                c = f"[{col.replace(']', ']]')}]"
                exprs.append(_TEXT_EXPR.get(typ, "{c}").format(c=c) + f" AS {c}")
                out = safe_name(col)
                if out != col:
                    renamed.setdefault(name, {})[col] = out
                fields.append(pa.field(out, arrow_type(typ, prec, scale)))
            rows = run(cur, f"SELECT {', '.join(exprs)} FROM [{schema}].[{table}]")
            schema_ = pa.schema(fields)
            arrays = [pa.array([r[i] for r in rows], type=f.type) for i, f in enumerate(schema_)]
            tables[name] = pa.Table.from_arrays(arrays, schema=schema_)
            sources[name] = f"{schema}.{table}"
        keys: dict[str, list[str]] = {}
        for schema, table, col in run(cur, PK_SQL):
            keys.setdefault(folder_name(schema, table), []).append(safe_name(col))
        rels: dict[str, dict] = {}
        for fk, ps, pt, pc, rs, rt, rc in run(cur, FK_SQL):
            r = rels.setdefault(fk, {"name": fk, "from": folder_name(ps, pt), "from_columns": [],
                                     "to": folder_name(rs, rt), "to_columns": []})
            r["from_columns"].append(safe_name(pc))
            r["to_columns"].append(safe_name(rc))
    relationships = [r for r in rels.values() if r["from"] in tables and r["to"] in tables]
    return tables, {"source_tables": sources, "keys": keys, "renamed_columns": renamed}, relationships


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sample", choices=sorted(SAMPLES), required=True)
    ap.add_argument("--server", default="localhost\\SQLEXPRESS")
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--formats", default=",".join(FORMATS))
    ap.add_argument("--work", type=Path, default=None,
                    help="Local scratch folder. For restores, SQL Server's service account must be able to read it.")
    ap.add_argument("--keep-source", action="store_true", help="Don't drop the source database afterwards.")
    args = ap.parse_args()
    formats = [f.strip() for f in args.formats.split(",") if f.strip()]
    spec = SAMPLES[args.sample]

    work = args.work or Path(tempfile.mkdtemp(prefix=f"{args.sample}_"))
    files = download(spec["urls"], work / "_download")
    load_source(spec, files, args.server)
    try:
        arrow_tables, meta, relationships = read_tables(args.server, spec["db"])
    finally:
        if not args.keep_source:
            drop_source(spec["db"], args.server)

    con = duckdb.connect()
    for name, tbl in arrow_tables.items():
        con.register("_src", tbl)
        con.execute(f'CREATE TABLE "{name}" AS SELECT * FROM _src')
        con.unregister("_src")

    dest = args.out / args.sample / "base"
    manifest = publish(
        con,
        work_root=work / args.sample / "base",
        dest=dest,
        tables=sorted(arrow_tables),
        formats=formats,
        namespace=args.sample,
        manifest_extra={
            "dataset": args.sample,
            "size": "base",
            "title": spec["title"],
            "source": spec["urls"],
            "license": spec["license"],
            "generator": "Loaded into SQL Server, read with mssql-python, exported with DuckDB.",
            **meta,
            "relationships": relationships,
        },
    )
    print(json.dumps({k: manifest[k] for k in ("dataset", "bytes_per_format", "all_ok")}, indent=2))
    print(f"{len(arrow_tables)} tables, {len(relationships)} relationships. Written to {dest}")
    if not manifest["all_ok"]:
        raise SystemExit("Row-count validation failed; see manifest.json")


if __name__ == "__main__":
    main()
