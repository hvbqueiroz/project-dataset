"""Generate TPC-H with DuckDB and export it as CSV, Parquet, JSON, Delta and Iceberg.

Layout: <out>/tpch/sf<SF>/<format>/<table>/...  plus <out>/tpch/sf<SF>/manifest.json

Usage:
    python generate_tpch.py --sf 0.1 --out .\data
"""

from __future__ import annotations

import argparse
import json
import shutil
import tempfile
from datetime import datetime, timezone
from hashlib import file_digest
from importlib.metadata import version
from pathlib import Path

import duckdb

TABLES = ["region", "nation", "customer", "orders", "lineitem", "part", "supplier", "partsupp"]
FORMATS = ["csv", "parquet", "json", "delta", "iceberg"]


def sf_label(sf: float) -> str:
    return f"sf{sf:g}"


def export_duckdb_formats(con, root: Path, formats: list[str]) -> None:
    opts = {
        "csv": "FORMAT csv, HEADER true, DELIMITER ','",
        "parquet": "FORMAT parquet, COMPRESSION snappy",
        "json": "FORMAT json",  # newline-delimited JSON, one object per line
    }
    for t in TABLES:
        for fmt in [f for f in formats if f in opts]:
            d = root / fmt / t
            d.mkdir(parents=True, exist_ok=True)
            con.execute(f"COPY {t} TO '{(d / f'{t}.{fmt}').as_posix()}' ({opts[fmt]})")


def export_delta(con, root: Path) -> None:
    from deltalake import write_deltalake

    for t in TABLES:
        d = root / "delta" / t
        if d.exists():
            shutil.rmtree(d)
        d.mkdir(parents=True)
        write_deltalake(str(d), con.sql(f"SELECT * FROM {t}").fetch_arrow_table(), mode="overwrite")


def export_iceberg(con, root: Path) -> None:
    # Iceberg metadata stores absolute file paths, so the table only works at the
    # location it was written to. Rewrite with the final URI before publishing to Azure.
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
        catalog.create_namespace("tpch", {"location": (wh / "tpch.db").as_posix()})
        for t in TABLES:
            arrow = con.sql(f"SELECT * FROM {t}").fetch_arrow_table()
            table = catalog.create_table(f"tpch.{t}", schema=arrow.schema)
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


def validate(con, root: Path, dest: Path, formats: list[str]) -> dict:
    con.execute("INSTALL delta; LOAD delta; INSTALL iceberg; LOAD iceberg;")
    results: dict = {}
    for t in TABLES:
        expected = con.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
        row: dict = {"expected_rows": expected}
        for fmt in formats:
            folder = dest / fmt / t
            try:
                if fmt == "iceberg":
                    meta = sorted((dest / "iceberg" / "tpch.db" / t / "metadata").glob("*.metadata.json"))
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


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sf", type=float, default=0.1)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--formats", default=",".join(FORMATS))
    ap.add_argument("--work", type=Path, default=None,
                    help="Local scratch folder for all exports except Iceberg.")
    args = ap.parse_args()
    formats = [f.strip() for f in args.formats.split(",") if f.strip()]

    work = args.work or Path(tempfile.mkdtemp(prefix="tpch_"))
    root = work / "tpch" / sf_label(args.sf)
    dest = args.out / "tpch" / sf_label(args.sf)
    work_path, dest_path = root.resolve(), dest.resolve()
    if work_path.is_relative_to(dest_path) or dest_path.is_relative_to(work_path):
        ap.error("--work and --out dataset directories must not overlap")
    root.mkdir(parents=True, exist_ok=True)

    con = duckdb.connect()
    con.execute("INSTALL tpch; LOAD tpch;")
    con.execute(f"CALL dbgen(sf => {args.sf})")

    export_duckdb_formats(con, root, formats)
    if "delta" in formats:
        export_delta(con, root)

    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(root, dest, ignore=shutil.ignore_patterns("iceberg", "manifest.json"))
    if "iceberg" in formats:
        export_iceberg(con, dest)

    checks = validate(con, root, dest, formats)
    manifest = {
        "dataset": "tpch",
        "scale_factor": args.sf,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "generator": "DuckDB tpch extension (dbgen). Not an official TPC-H benchmark result.",
        "versions": {pkg: version(pkg) for pkg in ("duckdb", "deltalake", "pyiceberg", "pyarrow")},
        "tables": TABLES,
        "bytes_per_format": {f: folder_size(dest / f) for f in formats},
        "validation": checks,
        "all_ok": all(v.get("ok") for row in checks.values() for v in row.values() if isinstance(v, dict)),
    }
    (dest / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(json.dumps({k: manifest[k] for k in ("scale_factor", "bytes_per_format", "all_ok")}, indent=2))
    print(f"Written to {dest}")
    if not manifest["all_ok"]:
        raise SystemExit("Row-count validation failed; see manifest.json")


if __name__ == "__main__":
    main()
