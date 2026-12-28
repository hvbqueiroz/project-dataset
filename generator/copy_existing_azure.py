"""Copy public Azure Blob containers to a local folder, verifying size and MD5.

Anonymous, read-only: uses the public List Blobs REST API and plain HTTPS downloads.
Skips files that are already complete, so it can be re-run safely after an interruption.

Usage:
    python copy_existing_azure.py --out .\data\existing-azure
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

SOURCES = [
    # (account, container, regex of blob names to exclude)
    ("publicsamples", "filesamples", None),
    ("tpcpublicstorage", "tpch", r"\.(bak|bacpac)$"),  # backups (15.9 GB) are out of scope
]
CHUNK = 8 * 1024 * 1024


def list_blobs(account: str, container: str) -> list[dict]:
    blobs, marker = [], ""
    while True:
        url = (f"https://{account}.blob.core.windows.net/{container}"
               f"?restype=container&comp=list&maxresults=5000")
        if marker:
            url += "&marker=" + urllib.parse.quote(marker)
        with urllib.request.urlopen(url) as r:
            root = ET.fromstring(r.read())
        for b in root.iter("Blob"):
            props = b.find("Properties")
            size = int(props.findtext("Content-Length") or 0)
            if size > 0:  # zero-length entries are folder markers
                blobs.append({"name": b.findtext("Name"), "size": size,
                              "md5": props.findtext("Content-MD5") or None})
        marker = root.findtext("NextMarker") or ""
        if not marker:
            return blobs


def md5_of(path: Path) -> str:
    h = hashlib.md5()
    with path.open("rb") as f:
        while chunk := f.read(CHUNK):
            h.update(chunk)
    return base64.b64encode(h.digest()).decode()


def is_complete(path: Path, blob: dict) -> bool:
    if not path.exists() or path.stat().st_size != blob["size"]:
        return False
    return blob["md5"] is None or md5_of(path) == blob["md5"]


def download(url: str, dest: Path, blob: dict) -> None:
    tmp = dest.with_name(dest.name + ".part")
    with urllib.request.urlopen(url) as r, tmp.open("wb") as f:
        while chunk := r.read(CHUNK):
            f.write(chunk)
    if not is_complete(tmp, blob):
        tmp.unlink(missing_ok=True)
        raise ValueError("size or MD5 mismatch")
    tmp.replace(dest)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()

    jobs = []
    for account, container, exclude in SOURCES:
        for b in list_blobs(account, container):
            if exclude and re.search(exclude, b["name"]):
                continue
            jobs.append((account, container, b))
    total = sum(b["size"] for *_, b in jobs)
    print(f"{len(jobs)} files, {total / 1e9:.2f} GB", flush=True)

    done, failed = 0, []
    for i, (account, container, b) in enumerate(jobs, 1):
        dest = args.out / account / container / Path(*b["name"].split("/"))
        dest.parent.mkdir(parents=True, exist_ok=True)
        status = "skip"
        if not is_complete(dest, b):
            url = (f"https://{account}.blob.core.windows.net/{container}/"
                   + urllib.parse.quote(b["name"]))
            for attempt in range(3):
                try:
                    download(url, dest, b)
                    status = "ok"
                    break
                except Exception as e:  # retry, then record
                    status = f"FAILED ({e})"
        if status.startswith("FAILED"):
            failed.append(b["name"])
        else:
            done += b["size"]
        print(f"[{i}/{len(jobs)}] {status:<6} {done / 1e9:6.2f}/{total / 1e9:.2f} GB  "
              f"{account}/{container}/{b['name']}", flush=True)

    print(f"DONE. {len(jobs) - len(failed)} ok, {len(failed)} failed.")
    for name in failed:
        print("  failed:", name)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
