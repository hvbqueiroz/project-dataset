"""Shared command-line and integrity checks for the synthetic datasets."""

from __future__ import annotations

import argparse
import json
import tempfile
from pathlib import Path
from time import perf_counter

import duckdb

from export_common import FORMATS, publish, q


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
    return ap


def seed_database(con, seed: int) -> None:
    # One DuckDB worker keeps the seeded random streams independent of scheduling.
    con.execute("SET threads = 1")
    con.execute("SELECT setseed(?)", [2 * seed / (2**32 - 1) - 1])


def relationship(name, child, child_columns, parent, parent_columns):
    return {
        "name": name, "from": child, "from_columns": child_columns,
        "to": parent, "to_columns": parent_columns,
    }


def verify(con, keys, relationships, rules):
    checks = {}
    for table, columns in keys.items():
        names = [q(col) for col in columns]
        key = names[0] if len(names) == 1 else f"ROW({', '.join(names)})"
        nulls = " OR ".join(f"{col} IS NULL" for col in names)
        duplicates, missing = con.execute(
            f"SELECT count(*) - count(DISTINCT {key}), count(*) FILTER (WHERE {nulls}) FROM {q(table)}"
        ).fetchone()
        checks[f"{table}: excess or null primary keys"] = duplicates + missing
    for rel in relationships:
        predicate = " AND ".join(
            f"c.{q(child)} = p.{q(parent)}"
            for child, parent in zip(rel["from_columns"], rel["to_columns"], strict=True)
        )
        checks[f"{rel['name']}: orphans"] = con.execute(
            f"SELECT count(*) FROM {q(rel['from'])} c ANTI JOIN {q(rel['to'])} p ON {predicate}"
        ).fetchone()[0]
    for name, query in rules.items():
        checks[name] = con.execute(query).fetchone()[0]
    failures = {name: count for name, count in checks.items() if count != 0}
    if failures:
        raise ValueError(f"Synthetic data failed integrity checks: {failures}")
    return checks


def generate(args, *, dataset, title, build, keys, relationships, rules):
    dest = args.out / dataset / args.size
    if dest.exists():
        raise FileExistsError(f"Refusing to overwrite an existing export: {dest}")
    if args.work is not None:
        if args.work.resolve().drive.startswith("\\\\"):
            raise ValueError("The export work folder must be local")
        args.work.mkdir(parents=True, exist_ok=True)
    knobs = {k: v for k, v in vars(args).items() if k not in {"out", "work", "size"}}
    started = perf_counter()
    with tempfile.TemporaryDirectory(prefix=f"pd_{dataset}_", dir=args.work) as scratch:
        work = Path(scratch)
        with duckdb.connect() as con:
            con.execute("SET temp_directory = ?", [str(work / "spill")])
            seed_database(con, args.seed)
            metrics = build(con, args)
            checks = verify(con, keys, relationships, rules)
            build_seconds = round(perf_counter() - started, 3)
            print(f"{dataset}: {len(checks)} integrity checks passed; exporting all five formats.", flush=True)
            if dest.exists():
                raise FileExistsError(f"Output appeared during generation: {dest}")
            manifest = publish(
                con, work_root=work / "export", dest=dest, tables=list(keys),
                formats=FORMATS, namespace=dataset,
                manifest_extra={
                    "dataset": dataset, "size": args.size, "title": title,
                    "source": "Synthetic; no external source data",
                    "license": "MIT, Project Dataset",
                    "generator": f"generate_{dataset}.py (seeded DuckDB SQL)",
                    "knobs": knobs, "keys": keys, "relationships": relationships,
                    "integrity_checks": checks, "build_and_integrity_seconds": build_seconds,
                    **metrics,
                },
            )
    print(json.dumps({
        "dataset": dataset, "size": args.size, "bytes_per_format": manifest["bytes_per_format"],
        "elapsed_seconds": round(perf_counter() - started, 3), "all_ok": manifest["all_ok"],
    }, indent=2))
    if not manifest["all_ok"]:
        raise SystemExit(f"Format validation failed: {dest / 'manifest.json'}")
