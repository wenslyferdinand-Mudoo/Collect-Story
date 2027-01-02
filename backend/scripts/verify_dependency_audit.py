"""Fail a QA dependency gate if its locked inventory was not fully audited."""
import argparse
import json
import re
from pathlib import Path


def _name(value: str) -> str:
    return re.sub(r"[-_.]+", "-", value).lower()


def locked_inventory(text: str) -> set[tuple[str, str]]:
    """Parse this repository's flat, exact, SHA256 requirements lock."""
    rows: set[tuple[str, str]] = set()
    current = None
    hashed = False
    for raw in text.splitlines():
        line = raw.strip().removesuffix("\\").strip()
        if not line or line.startswith("#"):
            continue
        if re.fullmatch(r"--hash=sha256:[0-9a-f]{64}", line):
            if current is None:
                raise ValueError("Hash without a locked package")
            hashed = True
            continue
        if current is not None and not hashed:
            raise ValueError("Locked package without a SHA256 hash")
        match = re.fullmatch(r"([A-Za-z0-9_.-]+)==([^\s;]+)", line)
        if not match:
            raise ValueError("Unsupported or unpinned lock entry")
        current = (_name(match[1]), match[2])
        if any(name == current[0] for name, _ in rows):
            raise ValueError("Duplicate locked package")
        rows.add(current)
        hashed = False
    if not rows or not hashed:
        raise ValueError("Empty lock or missing SHA256 hash")
    return rows


def verify_report(lock_text: str, report: dict) -> int:
    expected = locked_inventory(lock_text)
    dependencies = report.get("dependencies") if isinstance(report, dict) else None
    if not isinstance(dependencies, list):
        raise ValueError("Missing audit dependency inventory")
    actual: set[tuple[str, str]] = set()
    vulnerabilities = 0
    for row in dependencies:
        if (not isinstance(row, dict) or "skip_reason" in row
                or not isinstance(row.get("name"), str) or not isinstance(row.get("version"), str)
                or not isinstance(row.get("vulns"), list)):
            raise ValueError("Skipped or malformed audit dependency")
        coordinate = (_name(row["name"]), row["version"])
        if coordinate in actual:
            raise ValueError("Duplicate audit dependency")
        actual.add(coordinate)
        vulnerabilities += len(row["vulns"])
    if expected != actual:
        raise ValueError(f"Audit coverage mismatch: {len(expected - actual)} missing, "
                         f"{len(actual - expected)} unexpected")
    if vulnerabilities:
        raise ValueError(f"Audit contains {vulnerabilities} vulnerability reports")
    return len(actual)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("lock", type=Path)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    try:
        count = verify_report(args.lock.read_text(), json.loads(args.report.read_text()))
    except (OSError, ValueError) as exc:
        raise SystemExit(f"Dependency gate failed: {exc}") from None
    print(f"Dependency audit covers all {count} locked packages; no findings returned.")


if __name__ == "__main__":
    main()
