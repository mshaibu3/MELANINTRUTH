from __future__ import annotations

import hashlib
import json
import subprocess
import sys
from pathlib import Path


REPO = Path(__file__).resolve().parents[3]
SCRIPT = REPO / "melanintruth-ai/apps/mobile/tool/verify_store_launch.py"
STORE = REPO / "docs/mobile/store"
COMMIT = "a" * 40
VERSION = "0.11.0"
API_URL = "https://api.melanintruth.test"
PRIVACY_URL = "https://melanintruth.test/privacy"
SUPPORT_URL = "https://melanintruth.test/support"


def run_verifier(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(SCRIPT), *args],
        cwd=REPO,
        capture_output=True,
        check=False,
        text=True,
    )


def test_phase9_store_controls_pass() -> None:
    result = run_verifier("--mode", "controls")
    assert result.returncode == 0, result.stderr + result.stdout
    assert "controls policy verified" in result.stdout


def test_phase9_submission_requires_external_approval(tmp_path: Path) -> None:
    screenshots = tmp_path / "screenshots"
    for platform in ("android", "ios"):
        directory = screenshots / platform
        directory.mkdir(parents=True)
        (directory / "one.png").write_bytes(b"real-ui-evidence-one")
        (directory / "two.png").write_bytes(b"real-ui-evidence-two")

    evidence = json.loads(
        (STORE / "phase9-physical-device-evidence.template.json").read_text()
    )
    evidence.update(
        status="passed",
        build_commit=COMMIT,
        release_version=VERSION,
    )
    for record in evidence["records"]:
        record.update(
            device_model="Approved physical device",
            os_version="supported",
            tester="release-tester",
            timestamp_utc="2026-07-26T12:00:00Z",
            evidence_uri="https://evidence.melanintruth.test/device-run",
        )
        record["scenarios"] = {
            name: "pass" for name in record["scenarios"]
        }
    evidence_path = tmp_path / "evidence.json"
    evidence_path.write_text(json.dumps(evidence, separators=(",", ":")))

    approval = json.loads(
        (STORE / "phase9-release-approval.template.json").read_text()
    )
    approval.update(
        status="approved",
        release_version=VERSION,
        build_commit=COMMIT,
        production_api_base_url=API_URL,
        privacy_policy_url=PRIVACY_URL,
        support_url=SUPPORT_URL,
        physical_device_evidence_sha256=hashlib.sha256(
            evidence_path.read_bytes()
        ).hexdigest(),
    )
    for name in (
        "scientific_governance",
        "security",
        "privacy",
        "release_manager",
    ):
        approval[name] = {
            "approved": True,
            "approver": f"{name}-approver",
            "timestamp_utc": "2026-07-26T12:30:00Z",
        }
    approval_path = tmp_path / "approval.json"
    approval_path.write_text(json.dumps(approval))

    result = run_verifier(
        "--mode",
        "submission",
        "--approval",
        str(approval_path),
        "--evidence",
        str(evidence_path),
        "--screenshots",
        str(screenshots),
        "--commit",
        COMMIT,
        "--release-version",
        VERSION,
        "--production-api-base-url",
        API_URL,
        "--privacy-policy-url",
        PRIVACY_URL,
        "--support-url",
        SUPPORT_URL,
    )
    assert result.returncode == 0, result.stderr + result.stdout
    assert "submission policy verified" in result.stdout

    approval["status"] = "pending_external_approval"
    approval_path.write_text(json.dumps(approval))
    rejected = run_verifier(
        "--mode",
        "submission",
        "--approval",
        str(approval_path),
        "--evidence",
        str(evidence_path),
        "--screenshots",
        str(screenshots),
        "--commit",
        COMMIT,
        "--release-version",
        VERSION,
        "--production-api-base-url",
        API_URL,
        "--privacy-policy-url",
        PRIVACY_URL,
        "--support-url",
        SUPPORT_URL,
    )
    assert rejected.returncode != 0
    assert "release approval is not approved" in rejected.stderr
