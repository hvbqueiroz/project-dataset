"""Generate the synthetic healthcare dataset with the portable Synthea release."""

from __future__ import annotations

import argparse
import csv
import json
import re
import shutil
import subprocess
import tempfile
from datetime import date, timedelta
from hashlib import file_digest
from pathlib import Path
from time import perf_counter
from zipfile import ZipFile

import duckdb

from export_common import FORMATS, publish, q, verify_copy
from synthetic_common import positive_int, relationship

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = date(2026, 12, 31)
# Synthea records the contractual end of payer coverage, up to a year after simulation.
SIMULATION_END = date(2025, 12, 31)
AGE_RANGE = "1-140"
PATIENTS = 400

TABLES = (
    "allergies", "careplans", "claims", "claims_transactions", "conditions", "devices",
    "encounters", "imaging_studies", "immunizations", "medications", "observations",
    "organizations", "patients", "payer_transitions", "payers", "procedures", "providers", "supplies",
)
KEYS = {table: ["Id"] for table in (
    "careplans", "claims", "encounters", "organizations", "patients", "payers", "providers",
)}
KEYS["claims_transactions"] = ["ID"]

DATE_FIELDS = {
    "allergies": "START STOP", "careplans": "START STOP", "conditions": "START STOP",
    "patients": "BIRTHDATE DEATHDATE", "supplies": "DATE",
}
TIMESTAMP_FIELDS = {
    "claims": "CURRENTILLNESSDATE SERVICEDATE LASTBILLEDDATE1 LASTBILLEDDATE2 LASTBILLEDDATEP",
    "claims_transactions": "FROMDATE TODATE",
    "devices": "START STOP", "encounters": "START STOP",
    "imaging_studies": "DATE", "immunizations": "DATE", "medications": "START STOP",
    "observations": "DATE", "payer_transitions": "START_DATE END_DATE", "procedures": "START STOP",
}
MONEY_FIELDS = {
    "claims": "OUTSTANDING1 OUTSTANDING2 OUTSTANDINGP",
    "claims_transactions": "AMOUNT UNITAMOUNT PAYMENTS ADJUSTMENTS TRANSFERS OUTSTANDING",
    "encounters": "BASE_ENCOUNTER_COST TOTAL_CLAIM_COST PAYER_COVERAGE",
    "immunizations": "BASE_COST", "medications": "BASE_COST PAYER_COVERAGE TOTALCOST",
    "organizations": "REVENUE", "patients": "HEALTHCARE_EXPENSES HEALTHCARE_COVERAGE INCOME",
    "payers": "AMOUNT_COVERED AMOUNT_UNCOVERED REVENUE", "procedures": "BASE_COST",
}
COUNT_FIELDS = {
    "claims_transactions": "DIAGNOSISREF1 DIAGNOSISREF2 DIAGNOSISREF3 DIAGNOSISREF4 UNITS",
    "medications": "DISPENSES", "organizations": "UTILIZATION",
    "payers": ("COVERED_ENCOUNTERS UNCOVERED_ENCOUNTERS COVERED_MEDICATIONS UNCOVERED_MEDICATIONS "
               "COVERED_PROCEDURES UNCOVERED_PROCEDURES COVERED_IMMUNIZATIONS UNCOVERED_IMMUNIZATIONS "
               "UNIQUE_CUSTOMERS MEMBER_MONTHS"),
    "providers": "ENCOUNTERS PROCEDURES", "supplies": "QUANTITY",
}
DOUBLE_FIELDS = {
    "organizations": "LAT LON", "patients": "LAT LON", "payers": "QOLS_AVG", "providers": "LAT LON",
}
FK_SPECS = [
    ("encounters", "PATIENT", "patients", "Id", False),
    ("encounters", "ORGANIZATION", "organizations", "Id", False),
    ("encounters", "PROVIDER", "providers", "Id", False),
    ("encounters", "PAYER", "payers", "Id", False),
    ("claims", "PATIENTID", "patients", "Id", False),
    ("claims", "PROVIDERID", "providers", "Id", False),
    ("claims", "PRIMARYPATIENTINSURANCEID", "payers", "Id", True),
    ("claims", "SECONDARYPATIENTINSURANCEID", "payers", "Id", True),
    ("claims", "REFERRINGPROVIDERID", "providers", "Id", True),
    ("claims", "APPOINTMENTID", "encounters", "Id", True),
    ("claims", "SUPERVISINGPROVIDERID", "providers", "Id", True),
    ("claims_transactions", "CLAIMID", "claims", "Id", False),
    ("claims_transactions", "PATIENTID", "patients", "Id", False),
    ("claims_transactions", "PLACEOFSERVICE", "organizations", "Id", False),
    ("claims_transactions", "APPOINTMENTID", "encounters", "Id", True),
    ("claims_transactions", "PATIENTINSURANCEID", "payer_transitions", "MEMBERID", True),
    ("claims_transactions", "PROVIDERID", "providers", "Id", False),
    ("claims_transactions", "SUPERVISINGPROVIDERID", "providers", "Id", True),
    ("payer_transitions", "PATIENT", "patients", "Id", False),
    ("payer_transitions", "PAYER", "payers", "Id", False),
    ("payer_transitions", "SECONDARY_PAYER", "payers", "Id", True),
    ("providers", "ORGANIZATION", "organizations", "Id", False),
    ("medications", "PAYER", "payers", "Id", False),
]
for child in ("allergies", "careplans", "conditions", "devices", "imaging_studies",
              "immunizations", "medications", "observations", "procedures", "supplies"):
    FK_SPECS.extend([
        (child, "PATIENT", "patients", "Id", False),
        (child, "ENCOUNTER", "encounters", "Id", child == "observations"),
    ])
RELATIONSHIPS = [relationship(f"{table}.{col}", table, [col], parent, [key])
                 for table, col, parent, key, _ in FK_SPECS]


def portable_java() -> Path:
    matches = sorted((ROOT / ".jdk").glob("*/bin/java.exe"))
    if len(matches) != 1:
        raise FileNotFoundError("Expected exactly one portable JDK in the project .jdk directory.")
    return matches[0]


def build_command(java: Path, jar: Path, out: Path, patients: int) -> tuple[list[str], str]:
    with ZipFile(jar) as archive:
        build = archive.read("version.txt").decode("utf-8").strip()
        properties = archive.read("synthea.properties").decode("utf-8")
    exporters = re.findall(r"(?m)^(exporter\.[\w.]+\.export)\s*=", properties)
    if not {"exporter.csv.export", "exporter.fhir.export"} <= set(exporters):
        raise ValueError(f"Synthea {build} does not expose the expected CSV and FHIR exporters.")
    enabled = {"exporter.csv.export", "exporter.fhir.export"}
    switches = [f"--{name}={'true' if name in enabled else 'false'}" for name in sorted(set(exporters))]
    command = [
        str(java), "-Xmx8g", "-Duser.timezone=UTC", "-Dfile.encoding=UTF-8", "-jar", str(jar),
        "-s", "42", "-cs", "42", "-p", str(patients),
        "-r", REFERENCE.strftime("%Y%m%d"), "-E", SIMULATION_END.strftime("%Y%m%d"),
        "-a", AGE_RANGE,
        f"--exporter.baseDirectory={out}", "--exporter.years_of_history=10",
        "--exporter.fhir.bulk_data=true", "--exporter.fhir.transaction_bundle=false",
        "--exporter.fhir.use_us_core_ig=false",
        "--generate.thread_pool_size=4", "--generate.log_patients.detail=none", *switches, "Massachusetts",
    ]
    return command, build


def run_synthea(command: list[str], log: Path, patients: int) -> int:
    with log.open("xb") as stream:
        status = subprocess.run(command, cwd=log.parent, stdout=stream, stderr=subprocess.STDOUT)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    errors = [line for line in lines if re.match(
        r"^(?:[\w.$]+(?:Exception|Error):|Exception in thread|Error:)", line)]
    totals = [(int(match[1]), int(match[2])) for line in lines
              if (match := re.match(r"^Records: total=(\d+), alive=(\d+),", line))]
    if status.returncode or errors or len(totals) != 1 or totals[0][1] != patients:
        detail = errors[0] if errors else "\n".join(lines[-8:])
        raise RuntimeError(f"Synthea generation did not finish cleanly (exit {status.returncode}):\n{detail}")
    return totals[0][0]


def typed_columns(table: str) -> dict[str, str]:
    groups = [
        (DATE_FIELDS, "DATE"), (TIMESTAMP_FIELDS, "TIMESTAMP"), (MONEY_FIELDS, "DECIMAL(18,2)"),
        (COUNT_FIELDS, "BIGINT"), (DOUBLE_FIELDS, "DOUBLE"),
    ]
    return {col: kind for fields, kind in groups for col in fields.get(table, "").split()}


def load_csv_tables(con, folder: Path) -> None:
    sources = {path.stem.lower(): path for path in folder.glob("*.csv")}
    if set(sources) != set(TABLES):
        raise ValueError(f"Unexpected Synthea CSV inventory: {sorted(sources)}")
    for table in TABLES:
        path = sources[table]
        with path.open(encoding="utf-8-sig", newline="") as stream:
            headings = next(csv.reader(stream))
        types = typed_columns(table)
        if len(set(map(str.casefold, headings))) != len(headings) or not types.keys() <= set(headings):
            raise ValueError(f"Unexpected CSV column schema: {path.name}")
        source_types = {column: "VARCHAR" for column in headings}
        projections = []
        for column in headings:
            name, kind = q(column), types.get(column, "VARCHAR")
            value = f"regexp_replace({name}, 'Z$', '')" if kind == "TIMESTAMP" else name
            projections.append(f"CAST({value} AS {kind}) AS {name}")
        con.execute(
            f"CREATE TABLE {q(table)} AS SELECT {', '.join(projections)} "
            "FROM read_csv(?, columns=?, header=true, auto_detect=false, delim=',', quote='\"', escape='\"')",
            [str(path), source_types],
        )


def check_integrity(con) -> tuple[dict[str, int], dict[str, int]]:
    checks: dict[str, int] = {}
    allowed_null_counts: dict[str, int] = {}
    for table, (key,) in KEYS.items():
        checks[f"{table}.{key}: duplicate or null keys"] = con.execute(
            f"SELECT count(*) - count(DISTINCT {q(key)}) FROM {q(table)}"
        ).fetchall()[0][0]
    for table, col, parent, key, nullable in FK_SPECS:
        join_name = f"{table}.{col} -> {parent}.{key}"
        checks[f"{join_name}: orphans"] = con.execute(
            f"SELECT count(*) FROM {q(table)} AS c ANTI JOIN {q(parent)} AS p "
            f"ON c.{q(col)} = p.{q(key)} WHERE c.{q(col)} IS NOT NULL"
        ).fetchall()[0][0]
        missing = con.execute(
            f"SELECT count(*) FROM {q(table)} WHERE {q(col)} IS NULL"
        ).fetchall()[0][0]
        if nullable:
            allowed_null_counts[join_name] = missing
        else:
            checks[f"{join_name}: null required references"] = missing
    for fields, cutoff, operator in (
        (DATE_FIELDS, REFERENCE, ">"),
        (TIMESTAMP_FIELDS, REFERENCE + timedelta(days=1), ">="),
    ):
        for table, column_list in fields.items():
            columns = column_list.split()
            counts = con.execute(
                f"SELECT {', '.join(f'count(*) FILTER (WHERE {q(col)} {operator} ?)' for col in columns)} "
                f"FROM {q(table)}", [cutoff] * len(columns),
            ).fetchall()[0]
            checks.update({f"{table}.{col}: after reference date": count for col, count in zip(columns, counts, strict=True)})
    failures = {name: count for name, count in checks.items() if count}
    if failures:
        raise ValueError(f"Synthea integrity violations: {failures}")
    return checks, allowed_null_counts


def stage_fhir(folder: Path, stage: Path, exported: int) -> dict:
    stage.mkdir()
    files = sorted(folder.glob("*.ndjson"))
    inventory = {}
    for path in files:
        with path.open("rb") as stream:
            lines = 0
            for line in stream:
                if not line.strip():
                    raise ValueError(f"Blank record in Synthea FHIR resource file: {path}")
                lines += 1
        if not lines:
            raise ValueError(f"Empty Synthea FHIR resource file: {path}")
        shutil.copyfile(path, stage / path.name)
        inventory[path.name] = {"lines": lines, "bytes": path.stat().st_size}
    if inventory.get("Patient.ndjson", {}).get("lines") != exported:
        raise ValueError("FHIR Patient records do not match the generated cohort.")
    return inventory


def example_join(con) -> list[dict]:
    results = con.execute("""
        WITH patient_conditions AS (
            SELECT p.Id, date_sub('year', p.BIRTHDATE, c.START) AS age
            FROM conditions AS c JOIN patients AS p ON c.PATIENT = p.Id
        )
        SELECT CASE WHEN age < 18 THEN '<18' WHEN age < 40 THEN '18-39'
                    WHEN age < 65 THEN '40-64' ELSE '65+' END AS age_band,
               count(*) AS diagnoses, count(DISTINCT Id) AS patients
        FROM patient_conditions
        GROUP BY 1 ORDER BY min(age)
    """).fetchall()
    return [dict(zip(("age_band", "diagnoses", "patients"), row, strict=True)) for row in results]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--work", type=Path, help="Local parent for temporary files")
    parser.add_argument("--patients", type=positive_int, default=PATIENTS)
    parser.add_argument("--java", type=Path)
    parser.add_argument("--jar", type=Path, default=ROOT / ".synthea" / "synthea-with-dependencies.jar")
    args = parser.parse_args()
    dest = args.out / "synthea" / "small"
    if dest.exists():
        raise FileExistsError(f"Refusing to overwrite an existing export: {dest}")
    if args.work is not None:
        if args.work.resolve().drive.startswith("\\\\"):
            raise ValueError("The export work folder must be local.")
        args.work.mkdir(parents=True, exist_ok=True)
    java = (args.java or portable_java()).resolve(strict=True)
    jar = args.jar.resolve(strict=True)
    with jar.open("rb") as stream:
        jar_digest = file_digest(stream, "sha256").hexdigest()
    java_version = subprocess.run([str(java), "-version"], check=True, capture_output=True, text=True).stderr
    started = perf_counter()
    with tempfile.TemporaryDirectory(prefix="pd_synthea_", dir=args.work) as temp:
        work = Path(temp)
        raw = work / "synthea"
        command, build = build_command(java, jar, raw, args.patients)
        print(f"Generating {args.patients:,} patients with Synthea {build}.", flush=True)
        exported = run_synthea(command, work / "synthea.log", args.patients)
        generated = perf_counter()
        export_root = work / "export"
        export_root.mkdir()
        with duckdb.connect() as con:
            con.execute("SET temp_directory = ?", [str(work / "spill")])
            load_csv_tables(con, raw / "csv")
            checks, nulls = check_integrity(con)
            patient_count = con.execute("SELECT count(*) FROM patients").fetchall()[0][0]
            if patient_count != exported:
                raise ValueError(f"CSV has {patient_count} patients; Synthea reported {exported}.")
            join = example_join(con)
            fhir = stage_fhir(raw / "fhir", export_root / "fhir", exported)
            prepared = perf_counter()
            print(f"{len(checks)} integrity checks passed; exporting and validating all five formats.", flush=True)
            if dest.exists():
                raise FileExistsError(f"Output appeared during generation: {dest}")
            manifest = publish(
                con, work_root=export_root, dest=dest, tables=list(TABLES), formats=FORMATS, namespace="synthea",
                manifest_extra={
                    "dataset": "synthea", "size": "small", "title": "Synthetic healthcare",
                    "source": "MITRE Synthea synthetic patients; no real patient records",
                    "license": "Synthea synthetic data: public domain (MITRE). Synthea software: Apache 2.0.",
                    "generator": "generate_synthea.py", "java_version": java_version.strip(),
                    "synthea_build": build, "synthea_jar_sha256": jar_digest,
                    "synthea_command": command, "synthea_command_line": subprocess.list2cmdline(command),
                    "knobs": {"patients": args.patients, "seed": 42, "clinician_seed": 42,
                              "reference_date": REFERENCE.isoformat(), "simulation_end": SIMULATION_END.isoformat(),
                              "age_range_at_reference": AGE_RANGE, "years_of_history": 10, "region": "Massachusetts"},
                    "patients_exported": patient_count, "keys": KEYS, "relationships": RELATIONSHIPS,
                    "integrity_checks": checks, "allowed_null_references": nulls, "fhir": fhir,
                    "example_join": join,
                },
            )
        try:
            verify_copy(export_root / "fhir", dest / "fhir")
        except (ValueError, OSError):
            manifest["all_ok"] = False
            (dest / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            raise
        end = perf_counter()
        manifest["timing_seconds"] = {
            "synthea": round(generated - started, 3), "load_checks_and_fhir_staging": round(prepared - generated, 3),
            "formats_and_fhir_verification": round(end - prepared, 3), "total": round(end - started, 3),
        }
        (dest / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
        if not manifest["all_ok"]:
            raise RuntimeError(f"Synthea format validation failed: {dest / 'manifest.json'}")
    print(json.dumps({"patients_exported": exported, "bytes_per_format": manifest["bytes_per_format"],
                      "timing_seconds": manifest["timing_seconds"], "all_ok": True}, indent=2))


if __name__ == "__main__":
    main()
