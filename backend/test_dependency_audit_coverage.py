"""Synthetic requirements and reports only; no vulnerability-service calls."""
import pytest

from scripts.verify_dependency_audit import verify_report

LOCK = "Example_Pkg==1.2.3 \\\n    --hash=sha256:" + "a" * 64 + "\nOther==2.0 \\\n    --hash=sha256:" + "b" * 64


def report():
    return {"dependencies": [
        {"name": "example-pkg", "version": "1.2.3", "vulns": []},
        {"name": "other", "version": "2.0", "vulns": []},
    ]}


def test_all_locked_coordinates_verified():
    assert verify_report(LOCK, report()) == 2


@pytest.mark.parametrize("mutation", ["missing", "duplicate", "wrong_version", "skip", "finding"])
def test_incomplete_or_vulnerable_audit_never_passes(mutation):
    data = report()
    rows = data["dependencies"]
    if mutation == "missing":
        rows.pop()
    elif mutation == "duplicate":
        rows.append(rows[0])
    elif mutation == "wrong_version":
        rows[0]["version"] = "9"
    elif mutation == "skip":
        rows[0]["skip_reason"] = "No evidence"
    else:
        rows[0]["vulns"] = [{"id": "synthetic"}]
    with pytest.raises(ValueError):
        verify_report(LOCK, data)


def test_unhashed_or_unpinned_lock_cannot_pass():
    with pytest.raises(ValueError):
        verify_report("example-pkg==1.2.3", report())
    with pytest.raises(ValueError):
        verify_report("example-pkg>=1.2.3", report())
