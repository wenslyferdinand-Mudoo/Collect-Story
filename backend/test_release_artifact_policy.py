"""Guard real signing and Firebase configuration in the public repository."""
from pathlib import Path

import yaml


def test_real_release_artifacts_require_explicit_main_dispatch():
    workflow = Path(__file__).resolve().parents[1] / ".github/workflows/ci.yml"
    # BaseLoader preserves the YAML key "on" and boolean literals as strings.
    spec = yaml.load(workflow.read_text(encoding="utf-8"), Loader=yaml.BaseLoader)
    dispatch = spec["on"]["workflow_dispatch"]["inputs"]["authorize_real_release_artifacts"]
    assert dispatch["type"] == "boolean"
    assert dispatch["default"] == "false"
    assert dispatch["required"] == "true"

    steps = spec["jobs"]["android-release-build"]["steps"]
    gate = next(step for step in steps if step.get("id") == "release_secrets")
    assert gate["if"] == (
        "${{ github.event_name == 'workflow_dispatch' && "
        "github.ref == 'refs/heads/main' && inputs.authorize_real_release_artifacts }}"
    )

    for title in (
        "Prepare real Firebase configuration and upload key",
        "Build signed APK and AAB with real secrets",
        "Upload signed Android App Bundle",
    ):
        step = next(step for step in steps if step.get("name") == title)
        assert step["if"] == "steps.release_secrets.outputs.available == 'true'"

    # Public CI retains a compile/R8 gate without real signing configuration.
    assert any(step.get("name") == "Build release APK with R8 using ephemeral key (always required)"
               for step in steps)
