"""Shared export and validation for Project Dataset generators.

Every generator loads its tables into a DuckDB connection, then calls `publish()`,
which writes CSV, Parquet, JSON, Delta and Iceberg, validates counts and content
by reading every format back, and writes manifest.json.

Layout: <dest>/<format>/<table>/...  plus <dest>/manifest.json

Based on the server-tested TPC-H generator (generate_tpch.py), generalised so each
dataset only supplies its table list and namespace.
"""

from __future__ import annotations

import json
import shutil
from datetime import datetime, timezone
from hashlib import file_digest
from importlib.metadata import version
from pathlib import Path

FORMATS = ["csv", "parquet", "json", "delta", "iceberg"]
_DUCKDB_OPTS = {
    "csv": "FORMAT csv, HEADER true, DELIMITER ','",
    "parquet": "FORMAT parquet, COMPRESSION snappy",
    "json": "FORMAT json",  # newline-delimited JSON, one object per line
}


def q(name: str) -> str:
    """Quote an identifier; some table names (e.g. `date`) are SQL keywords."""
    return '"' + name.replace('"', '""') + '"'


def s(text: str) -> str:
    return "'" + text.replace("'", "''") + "'"


def describe(con, table):
    return [(column, ty) for column, ty, *_ in con.execute(f"DESCRIBE {q(table)}").fetchall()]


def export_duckdb_formats(con, root: Path, tables: list[str], formats: list[str], *,
                          split_parquet: bool = False) -> None:
    for t in tables:
        for fmt in [f for f in formats if f in _DUCKDB_OPTS]:
            d = root / fmt / t
            d.mkdir(parents=True, exist_ok=True)
            options = _DUCKDB_OPTS[fmt]
            if split_parquet and fmt == "parquet":
                path = d
                options += ", FILE_SIZE_BYTES '256MB', FILENAME_PATTERN 'part_{i}'"
            else:
                path = d / f"{t}.{fmt}"
            source = q(t)
            if fmt in {"csv", "json"}:
                # CSV uses bare hex accepted by SQL Server's CSV bulk parser.
                encoder = "hex" if fmt == "csv" else "to_base64"
                columns = describe(con, t)
                if any(ty == "BLOB" or (fmt == "csv" and ty == "BOOLEAN") for _, ty in columns):
                    source = "(SELECT " + ", ".join(
                        f"{encoder}({q(n)}) AS {q(n)}" if ty == "BLOB" else
                        f"CAST({q(n)} AS INTEGER) AS {q(n)}" if fmt == "csv" and ty == "BOOLEAN" else q(n)
                        for n, ty in columns
                    ) + f" FROM {source})"
            con.execute(f"COPY {source} TO {s(path.as_posix())} ({options})")


def export_delta(con, root: Path, tables: list[str], *, stream: bool = False) -> None:
    from deltalake import write_deltalake

    for t in tables:
        d = root / "delta" / t
        if d.exists():
            shutil.rmtree(d)
        d.mkdir(parents=True)
        query = con.sql(f"SELECT * FROM {q(t)}")
        if stream:
            write_deltalake(str(d), query.to_arrow_reader(batch_size=65_536),
                            mode="overwrite", target_file_size=256 * 1024**2)
        else:
            write_deltalake(str(d), query.fetch_arrow_table(), mode="overwrite")


def iceberg_catalog(wh: Path):
    from pyiceberg.catalog.sql import SqlCatalog
    from sqlalchemy.engine import URL

    return SqlCatalog(
        "local", uri=URL.create("sqlite", database=str(wh / "catalog.db")).render_as_string(),
        warehouse=wh.as_posix(),
    )


def export_iceberg(con, root: Path, tables: list[str], namespace: str) -> None:
    # Iceberg metadata stores absolute file paths. Write at the final location.
    wh = (root / "iceberg").absolute()
    if wh.exists():
        shutil.rmtree(wh)
    wh.mkdir(parents=True)
    catalog = iceberg_catalog(wh)
    try:
        catalog.create_namespace(namespace, {"location": (wh / f"{namespace}.db").as_posix()})
        for t in tables:
            arrow = con.sql(f"SELECT * FROM {q(t)}").fetch_arrow_table()
            table = catalog.create_table(f"{namespace}.{t}", schema=arrow.schema)
            # An empty append writes a manifest DuckDB cannot read.
            if arrow.num_rows:
                table.append(arrow)
    finally:
        catalog.close()


def verify_copy(source: Path, dest: Path) -> None:
    source_files = {p.relative_to(source) for p in source.rglob("*") if p.is_file()}
    dest_files = {p.relative_to(dest) for p in dest.rglob("*") if p.is_file()}
    if source_files != dest_files:
        raise ValueError(f"Copied files differ from the source: {dest}")
    for name in source_files:
        with (source / name).open("rb") as original, (dest / name).open("rb") as copied:
            if file_digest(original, "sha256").digest() != file_digest(copied, "sha256").digest():
                raise ValueError(f"Copied file differs from the source: {dest / name}")


def table_checksum(con, relation, columns, parameters=(), text_format=None):
    """Count plus sum of unsigned row hashes; preserve NULLs, duplicates and types."""
    project = []
    for column, ty in columns:
        col = q(column)
        if ty == "BLOB" and text_format:
            decoder = "unhex" if text_format == "csv" else "from_base64"
            project.append(f"{decoder}({col})")
        else:
            project.append(f"CAST({col} AS {ty})")
    count, checksum = con.execute(
        f"SELECT count(*), coalesce(sum(hash({', '.join(project)})::HUGEINT), 0) FROM {relation}",
        parameters,
    ).fetchall()[0]
    return count, str(checksum)


def iceberg_checksum(con, root: Path, namespace: str, table: str, columns):
    # DuckDB's Iceberg extension can lose the UNC prefix inside Avro manifests.
    # Let the catalog resolve the files, then hash the typed Arrow stream in DuckDB.
    catalog = iceberg_catalog((root / "iceberg").absolute())
    try:
        reader = catalog.load_table(f"{namespace}.{table}").scan().to_arrow_batch_reader()
        con.register("_iceberg_readback", reader)
        try:
            return table_checksum(con, "_iceberg_readback", columns)
        finally:
            con.unregister("_iceberg_readback")
    finally:
        catalog.close()


def validate(con, root: Path, dest: Path, tables: list[str], formats: list[str], namespace: str):
    if "delta" in formats:
        con.execute("INSTALL delta; LOAD delta;")
    results, checksums = {}, {}
    for t in tables:
        columns = describe(con, t)
        expected, digest = table_checksum(con, q(t), columns)
        row: dict = {"expected_rows": expected}
        content = {"expected": digest, "formats": {}}
        types = "{" + ", ".join(f"{s(n)}: {s('VARCHAR' if ty == 'BLOB' else ty)}" for n, ty in columns) + "}"
        for fmt in formats:
            folder = dest / fmt / t
            try:
                if fmt == "iceberg":
                    got, actual = iceberg_checksum(con, dest, namespace, t, columns)
                elif fmt == "delta":
                    # DuckDB's Delta kernel cannot open Windows UNC table URLs.
                    if folder.absolute().drive.startswith("\\\\"):
                        staged = root / fmt / t
                        verify_copy(staged, folder)
                        folder = staged
                    got, actual = table_checksum(con, "delta_scan(?)", columns, (folder.as_posix(),))
                else:
                    reader = {
                        "csv": (f"read_csv(?, columns={types}, header=true, auto_detect=false, "
                                "delim=',', quote='\"', escape='\"', allow_quoted_nulls=false)"),
                        "parquet": "read_parquet(?)",
                        "json": f"read_json(?, columns={types}, format='newline_delimited')",
                    }[fmt]
                    path = [p.as_posix() for p in sorted(folder.glob(f"*.{fmt}"))]
                    got, actual = table_checksum(con, reader, columns, (path,),
                                                 text_format=fmt if fmt in {"csv", "json"} else None)
                content["formats"][fmt] = actual
                row[fmt] = {"rows": got, "ok": got == expected and actual == digest}
            except Exception as e:  # record, don't stop: the manifest is the test report
                row[fmt] = {"ok": False, "error": str(e)[:300]}
        results[t] = row
        checksums[t] = content
    return results, checksums


def folder_size(p: Path) -> int:
    return sum(f.stat().st_size for f in p.rglob("*") if f.is_file())


def publish(con, *, work_root: Path, dest: Path, tables: list[str], formats: list[str],
            namespace: str, manifest_extra: dict, large_tables: bool = False) -> dict:
    """Export, copy to dest, validate and write manifest.json. Returns the manifest."""
    work_path, dest_path = work_root.resolve(), dest.resolve()
    if work_path.is_relative_to(dest_path) or dest_path.is_relative_to(work_path):
        raise ValueError("work and destination directories must not overlap")
    work_root.mkdir(parents=True, exist_ok=True)

    export_duckdb_formats(con, work_root, tables, formats, split_parquet=large_tables)
    if "delta" in formats:
        export_delta(con, work_root, tables, stream=large_tables)

    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(work_root, dest, ignore=shutil.ignore_patterns("iceberg", "manifest.json"))
    if "iceberg" in formats:
        export_iceberg(con, dest, tables, namespace)

    checks, checksums = validate(con, work_root, dest, tables, formats, namespace)
    manifest = {
        **manifest_extra,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "versions": {pkg: version(pkg) for pkg in ("duckdb", "deltalake", "pyiceberg", "pyarrow",
                                                   "py7zr", "mssql-python", "holidays")},
        "tables": tables,
        "schema": {
            t: [{"column": c, "type": ty} for c, ty, *_ in con.execute(f"DESCRIBE {q(t)}").fetchall()]
            for t in tables
        },
        "bytes_per_format": {f: folder_size(dest / f) for f in formats},
        "validation": checks,
        "content_checksum_algorithm": "DuckDB sum(hash(typed columns in schema order)::HUGEINT), empty sum 0",
        "content_checksums": checksums,
        "all_ok": all(v.get("ok") for row in checks.values() for v in row.values() if isinstance(v, dict)),
    }
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return manifest
