"""Shared export and validation for Project Dataset generators.

Every generator loads its tables into a DuckDB connection, then calls `publish()`,
which writes CSV, Parquet, JSON, Delta and Iceberg, validates row counts by reading
every format back, and writes manifest.json.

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
            con.execute(f"COPY {q(t)} TO '{path.as_posix()}' ({options})")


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


def export_iceberg(con, root: Path, tables: list[str], namespace: str) -> None:
    # Iceberg metadata stores absolute file paths, so the table only works at the
    # location it was written to. Write it at the final location.
    from pyiceberg.catalog.sql import SqlCatalog
    from sqlalchemy.engine import URL

    wh = (root / "iceberg").absolute()
    if wh.exists():
        shutil.rmtree(wh)
    wh.mkdir(parents=True)
    catalog = SqlCatalog(
        "local",
        uri=URL.create("sqlite", database=str(wh / "catalog.db")).render_as_string(),
        warehouse=wh.as_posix(),
    )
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


def validate(con, root: Path, dest: Path, tables: list[str], formats: list[str], namespace: str) -> dict:
    for extension in ("delta", "iceberg"):
        if extension in formats:
            con.execute(f"INSTALL {extension}; LOAD {extension};")
    results: dict = {}
    for t in tables:
        expected = con.execute(f"SELECT count(*) FROM {q(t)}").fetchone()[0]
        row: dict = {"expected_rows": expected}
        for fmt in formats:
            folder = dest / fmt / t
            try:
                if fmt == "iceberg":
                    meta = sorted((dest / "iceberg" / f"{namespace}.db" / t / "metadata").glob("*.metadata.json"))
                    reader, path = "iceberg_scan(?)", meta[-1].as_posix()
                elif fmt == "delta":
                    # DuckDB's Delta kernel cannot open Windows UNC table URLs.
                    if folder.absolute().drive.startswith("\\\\"):
                        staged = root / fmt / t
                        verify_copy(staged, folder)
                        folder = staged
                    reader, path = "delta_scan(?)", folder.as_posix()
                else:
                    reader = {
                        "csv": "read_csv(?, header=true)",
                        "parquet": "read_parquet(?)",
                        "json": "read_json(?)",
                    }[fmt]
                    path = [p.as_posix() for p in sorted(folder.glob(f"*.{fmt}"))]
                got = con.execute(f"SELECT count(*) FROM {reader}", [path]).fetchone()[0]
                row[fmt] = {"rows": got, "ok": got == expected}
            except Exception as e:  # record, don't stop: the manifest is the test report
                row[fmt] = {"ok": False, "error": str(e)[:300]}
        results[t] = row
    return results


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

    checks = validate(con, work_root, dest, tables, formats, namespace)
    manifest = {
        **manifest_extra,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "versions": {pkg: version(pkg) for pkg in ("duckdb", "deltalake", "pyiceberg", "pyarrow")},
        "tables": tables,
        "schema": {
            t: [{"column": c, "type": ty} for c, ty, *_ in con.execute(f"DESCRIBE {q(t)}").fetchall()]
            for t in tables
        },
        "bytes_per_format": {f: folder_size(dest / f) for f in formats},
        "validation": checks,
        "all_ok": all(v.get("ok") for row in checks.values() for v in row.values() if isinstance(v, dict)),
    }
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return manifest
