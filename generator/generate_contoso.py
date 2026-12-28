"""Convert SQLBI's ready-to-use Contoso V2 data to CSV, Parquet, JSON, Delta and Iceberg.

Source: https://github.com/sql-bi/Contoso-Data-Generator-V2-Data (MIT), release `ready-to-use-data`.
We download the Parquet set for a size and re-export it with export_common.publish().

Layout: <out>/contoso/<size>/<format>/<table>/...  plus manifest.json

Usage:
    python generate_contoso.py --size 1m --out .\data
"""

from __future__ import annotations

import argparse
import json
import tempfile
import urllib.request
from pathlib import Path

import duckdb
import py7zr

from export_common import FORMATS, publish, q

RELEASE_URL = "https://github.com/sql-bi/Contoso-Data-Generator-V2-Data/releases/download/ready-to-use-data"
# 100m is split into multi-part archives (about 6 GB of Parquet) and is out of scope for now.
SIZES = ["10k", "100k", "1m", "10m"]


def download(size: str, cache: Path) -> Path:
    cache.mkdir(parents=True, exist_ok=True)
    archive = cache / f"parquet-{size}.7z"
    if not archive.exists():
        tmp = archive.with_suffix(".part")
        urllib.request.urlretrieve(f"{RELEASE_URL}/parquet-{size}.7z", tmp)
        tmp.rename(archive)
    return archive


def extract(archive: Path, target: Path) -> list[Path]:
    target.mkdir(parents=True, exist_ok=True)
    with py7zr.SevenZipFile(archive, "r") as z:
        z.extractall(target)
    return sorted(target.rglob("*.parquet"))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--size", choices=SIZES, default="1m")
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--formats", default=",".join(FORMATS))
    ap.add_argument("--work", type=Path, default=None,
                    help="Local scratch folder for the download and all exports except Iceberg.")
    args = ap.parse_args()
    formats = [f.strip() for f in args.formats.split(",") if f.strip()]

    work = args.work or Path(tempfile.mkdtemp(prefix="contoso_"))
    archive = download(args.size, work / "_download")
    files = extract(archive, work / "_source" / args.size)
    if not files:
        raise SystemExit(f"No Parquet files found in {archive}")

    # One Parquet file per table in the release (e.g. sales.parquet). If a future
    # release splits a table into several files, group them by parent folder instead.
    tables: dict[str, list[str]] = {}
    for f in files:
        tables.setdefault(f.stem.lower(), []).append(f.as_posix())

    con = duckdb.connect()
    for t, paths in tables.items():
        con.execute(f"CREATE TABLE {q(t)} AS SELECT * FROM read_parquet(?)", [paths])

    dest = args.out / "contoso" / args.size
    manifest = publish(
        con,
        work_root=work / "contoso" / args.size,
        dest=dest,
        tables=sorted(tables),
        formats=formats,
        namespace="contoso",
        manifest_extra={
            "dataset": "contoso",
            "size": args.size,
            "source": f"{RELEASE_URL}/parquet-{args.size}.7z",
            "generator": "SQLBI Contoso Data Generator V2, ready-to-use data (MIT). Re-exported with DuckDB.",
        },
    )
    print(json.dumps({k: manifest[k] for k in ("size", "bytes_per_format", "all_ok")}, indent=2))
    print(f"Written to {dest}")
    if not manifest["all_ok"]:
        raise SystemExit("Row-count validation failed; see manifest.json")


if __name__ == "__main__":
    main()
