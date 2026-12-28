"""Export the MySQL Employees sample database (datacharmer/test_db) to all formats.

The source is MySQL dump files (`INSERT INTO ... VALUES (...),(...)`). They're parsed
into DuckDB tables with the original schema, checked against the row counts the
source project publishes, and exported with export_common.publish().

License: CC BY-SA 3.0. Copyright (C) 2007, 2008 MySQL AB; data by Fusheng Wang and
Carlo Zaniolo; schema by Giuseppe Maxia; conversion by Patrick Crews.
The republished copies stay under CC BY-SA 3.0.

Layout: <out>/employees/base/<format>/<table>/...  plus manifest.json

Usage:
    python generate_employees.py --out .\\data
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import tempfile
import urllib.request
from pathlib import Path

import duckdb

from export_common import FORMATS, publish, q

RAW = "https://raw.githubusercontent.com/datacharmer/test_db/master"
TABLES = {
    "departments": ("dept_no CHAR(4), dept_name VARCHAR(40)", ["load_departments.dump"], 9),
    "employees": ("emp_no INTEGER, birth_date DATE, first_name VARCHAR(14), last_name VARCHAR(16), "
                  "gender VARCHAR(1), hire_date DATE", ["load_employees.dump"], 300024),
    "dept_emp": ("emp_no INTEGER, dept_no CHAR(4), from_date DATE, to_date DATE", ["load_dept_emp.dump"], 331603),
    "dept_manager": ("emp_no INTEGER, dept_no CHAR(4), from_date DATE, to_date DATE",
                     ["load_dept_manager.dump"], 24),
    "titles": ("emp_no INTEGER, title VARCHAR(50), from_date DATE, to_date DATE", ["load_titles.dump"], 443308),
    "salaries": ("emp_no INTEGER, salary INTEGER, from_date DATE, to_date DATE",
                 ["load_salaries1.dump", "load_salaries2.dump", "load_salaries3.dump"], 2844047),
}
KEYS = {
    "departments": ["dept_no"], "employees": ["emp_no"], "dept_emp": ["emp_no", "dept_no"],
    "dept_manager": ["emp_no", "dept_no"], "titles": ["emp_no", "title", "from_date"],
    "salaries": ["emp_no", "from_date"],
}
RELATIONSHIPS = [
    {"name": f"fk_{t}_{c}", "from": t, "from_columns": [c], "to": to, "to_columns": [c]}
    for t, c, to in [
        ("dept_emp", "emp_no", "employees"), ("dept_emp", "dept_no", "departments"),
        ("dept_manager", "emp_no", "employees"), ("dept_manager", "dept_no", "departments"),
        ("titles", "emp_no", "employees"), ("salaries", "emp_no", "employees"),
    ]
]
TUPLE = re.compile(r"\(([^()]*)\)")


def dump_to_csv(dumps: list[Path], target: Path) -> None:
    with target.open("w", newline="", encoding="utf-8") as out:
        w = csv.writer(out)
        for d in dumps:
            text = d.read_text(encoding="utf-8")
            for stmt in text.split("INSERT INTO")[1:]:
                body = stmt.split("VALUES", 1)[1]
                for m in TUPLE.finditer(body):
                    w.writerow(next(csv.reader([m.group(1)], quotechar="'", escapechar="\\")))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--formats", default=",".join(FORMATS))
    ap.add_argument("--work", type=Path, default=None)
    args = ap.parse_args()
    formats = [f.strip() for f in args.formats.split(",") if f.strip()]

    work = args.work or Path(tempfile.mkdtemp(prefix="employees_"))
    cache = work / "_download"
    cache.mkdir(parents=True, exist_ok=True)

    con = duckdb.connect()
    for t, (cols, dumps, expected) in TABLES.items():
        files = []
        for name in dumps:
            f = cache / name
            if not f.exists():
                urllib.request.urlretrieve(f"{RAW}/{name}", f)
            files.append(f)
        staged = cache / f"{t}.csv"
        dump_to_csv(files, staged)
        con.execute(f"CREATE TABLE {q(t)} ({cols})")
        con.execute(f"INSERT INTO {q(t)} SELECT * FROM read_csv(?, header=false, columns=?, quote='\"')",
                    [staged.as_posix(), {c.split()[0]: " ".join(c.split()[1:]) for c in cols.split(", ")}])
        got = con.execute(f"SELECT count(*) FROM {q(t)}").fetchone()[0]
        if got != expected:
            raise SystemExit(f"{t}: parsed {got} rows, the source publishes {expected}")

    dest = args.out / "employees" / "base"
    manifest = publish(
        con,
        work_root=work / "employees" / "base",
        dest=dest,
        tables=list(TABLES),
        formats=formats,
        namespace="employees",
        manifest_extra={
            "dataset": "employees",
            "size": "base",
            "title": "MySQL Employees sample database",
            "source": f"{RAW}/",
            "license": "CC BY-SA 3.0. Copyright (C) 2007, 2008 MySQL AB; original data by Fusheng Wang and "
                       "Carlo Zaniolo; schema by Giuseppe Maxia; conversion by Patrick Crews. "
                       "https://github.com/datacharmer/test_db",
            "generator": "Parsed MySQL dump files, exported with DuckDB.",
            "keys": KEYS,
            "relationships": RELATIONSHIPS,
        },
    )
    print(json.dumps({k: manifest[k] for k in ("dataset", "bytes_per_format", "all_ok")}, indent=2))
    print(f"Written to {dest}")
    if not manifest["all_ok"]:
        raise SystemExit("Row-count validation failed; see manifest.json")


if __name__ == "__main__":
    main()
