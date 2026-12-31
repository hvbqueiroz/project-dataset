"""Shared command-line and integrity checks for the synthetic datasets."""

from __future__ import annotations

import argparse
import json
import tempfile
from math import ceil
from pathlib import Path
from time import perf_counter

import duckdb

from export_common import FORMATS, publish, q

LARGE_FORMATS = ["parquet", "delta"]
KEY_BATCH_ROWS = 5_000_000


def positive_int(value: str) -> int:
    number = int(value)
    if not 0 < number <= 2**31 - 1:
        raise argparse.ArgumentTypeError("must be a positive 32-bit integer")
    return number


def seed_int(value: str) -> int:
    number = int(value)
    if not 0 <= number < 2**32:
        raise argparse.ArgumentTypeError("seed must be between 0 and 4294967295")
    return number


def parser(description: str) -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(description=description)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--work", type=Path, help="Local parent for temporary export files and DuckDB spill")
    ap.add_argument("--size", choices=("small", "large"), default="small")
    ap.add_argument("--seed", type=seed_int, default=42)
    ap.add_argument("--formats", choices=("parquet,delta",), help="Large exports are Parquet and Delta only")
    ap.add_argument("--memory-limit", help="DuckDB memory limit, including units")
    return ap


def seed_database(con, seed: int) -> None:
    # One DuckDB worker keeps the seeded random streams independent of scheduling.
    con.execute("SET threads = 1")
    con.execute("SELECT setseed(?)", [2 * seed / (2**32 - 1) - 1])
    con.execute(f"""
        CREATE TEMP MACRO uniform_at(a, b, salt) AS
            ((hash(hash({seed}, a, b, salt)) % 9007199254740991)::DOUBLE + 0.5) / 9007199254740992.0;
        CREATE TEMP MACRO normal_at(a, b, salt) AS
            sqrt(-2 * ln(uniform_at(a, b, salt || ':r'))) * cos(2 * pi() * uniform_at(a, b, salt || ':angle'));
    """)


def relationship(name, child, child_columns, parent, parent_columns):
    return {
        "name": name, "from": child, "from_columns": child_columns,
        "to": parent, "to_columns": parent_columns,
    }


def key_batches(con, table, first_column):
    column = q(first_column)
    count, lo, hi = con.execute(
        f"SELECT count(*), min({column}), max({column}) FROM {q(table)}"
    ).fetchall()[0]
    if count <= KEY_BATCH_ROWS or not isinstance(lo, int) or not isinstance(hi, int):
        return []
    width = max(1, ceil((hi - lo + 1) / ceil(count / KEY_BATCH_ROWS)))
    return [(low, min(low + width - 1, hi)) for low in range(lo, hi + 1, width)]


def verify(con, keys, relationships, rules, *, large=False):
    checks = {}
    batches = {table: key_batches(con, table, columns[0]) for table, columns in keys.items()} if large else {}
    for table, columns in keys.items():
        names = [q(col) for col in columns]
        key = names[0] if len(names) == 1 else f"ROW({', '.join(names)})"
        nulls = " OR ".join(f"{col} IS NULL" for col in names)
        if spans := batches.get(table):
            duplicates = sum(
                con.execute(f"SELECT count(*) - count(DISTINCT {key}) FROM {q(table)} "
                            f"WHERE {names[0]} BETWEEN ? AND ?", bounds).fetchall()[0][0]
                for bounds in spans
            )
            missing = con.execute(
                f"SELECT count(*) FROM {q(table)} WHERE {nulls}"
            ).fetchall()[0][0]
        else:
            duplicates, missing = con.execute(
                f"SELECT count(*) - count(DISTINCT {key}), count(*) FILTER (WHERE {nulls}) FROM {q(table)}"
            ).fetchall()[0]
        checks[f"{table}: excess or null primary keys"] = duplicates + missing
    for rel in relationships:
        predicate = " AND ".join(
            f"c.{q(child)} = p.{q(parent)}"
            for child, parent in zip(rel["from_columns"], rel["to_columns"], strict=True)
        )
        child, parent = q(rel["from"]), q(rel["to"])
        if (spans := batches.get(rel["to"])) and keys[rel["to"]][0] == rel["to_columns"][0]:
            child_col, parent_col = q(rel["from_columns"][0]), q(rel["to_columns"][0])
            orphans = con.execute(
                f"SELECT count(*) FROM {child} WHERE {child_col} IS NULL OR {child_col} NOT BETWEEN ? AND ?",
                [spans[0][0], spans[-1][1]],
            ).fetchall()[0][0]
            for lo, hi in spans:
                orphans += con.execute(
                    f"SELECT count(*) FROM (SELECT * FROM {child} WHERE {child_col} BETWEEN ? AND ?) c "
                    f"ANTI JOIN (SELECT * FROM {parent} WHERE {parent_col} BETWEEN ? AND ?) p ON {predicate}",
                    [lo, hi, lo, hi],
                ).fetchall()[0][0]
        else:
            orphans = con.execute(
                f"SELECT count(*) FROM {child} c ANTI JOIN {parent} p ON {predicate}"
            ).fetchall()[0][0]
        checks[f"{rel['name']}: orphans"] = orphans
    for name, query in rules.items():
        checks[name] = con.execute(query).fetchall()[0][0]
    failures = {name: count for name, count in checks.items() if count != 0}
    if failures:
        raise ValueError(f"Synthetic data failed integrity checks: {failures}")
    return checks


def generate(args, *, dataset, title, build, keys, relationships, rules):
    large = args.size == "large"
    if args.formats is not None and not large:
        raise ValueError("Small exports must include all five formats; --formats is for large exports only.")
    formats = LARGE_FORMATS if large else FORMATS
    dest = args.out / dataset / args.size
    if dest.exists():
        raise FileExistsError(f"Refusing to overwrite an existing export: {dest}")
    if args.work is not None:
        if args.work.resolve().drive.startswith("\\\\"):
            raise ValueError("The export work folder must be local")
        args.work.mkdir(parents=True, exist_ok=True)
    knobs = {k: v for k, v in vars(args).items() if k not in {"out", "work", "size", "formats", "memory_limit"}}
    started = perf_counter()
    with tempfile.TemporaryDirectory(prefix=f"pd_{dataset}_", dir=args.work) as scratch:
        work = Path(scratch)
        with duckdb.connect(str(work / "data.duckdb") if large else ":memory:") as con:
            con.execute("SET temp_directory = ?", [str(work / "spill")])
            if args.memory_limit is not None:
                con.execute("SET memory_limit = ?", [args.memory_limit])
            seed_database(con, args.seed)
            memory_limit = con.execute("SELECT current_setting('memory_limit')").fetchall()[0][0]
            metrics = build(con, args)
            checks = verify(con, keys, relationships, rules, large=large)
            build_seconds = round(perf_counter() - started, 3)
            print(f"{dataset}: {len(checks)} integrity checks passed; exporting {', '.join(formats)}.", flush=True)
            if dest.exists():
                raise FileExistsError(f"Output appeared during generation: {dest}")
            manifest = publish(
                con, work_root=work / "export", dest=dest, tables=list(keys),
                formats=formats, namespace=dataset, large_tables=large,
                manifest_extra={
                    "dataset": dataset, "size": args.size, "title": title,
                    "source": "Synthetic; no external source data",
                    "license": "MIT, Project Dataset",
                    "generator": f"generate_{dataset}.py (seeded DuckDB SQL)",
                    "knobs": knobs, "keys": keys, "relationships": relationships,
                    "integrity_checks": checks, "build_and_integrity_seconds": build_seconds,
                    **({"duckdb_memory_limit": memory_limit} if large else {}),
                    **metrics,
                },
            )
    print(json.dumps({
        "dataset": dataset, "size": args.size, "bytes_per_format": manifest["bytes_per_format"],
        "elapsed_seconds": round(perf_counter() - started, 3), "all_ok": manifest["all_ok"],
    }, indent=2))
    if not manifest["all_ok"]:
        raise SystemExit(f"Format validation failed: {dest / 'manifest.json'}")
