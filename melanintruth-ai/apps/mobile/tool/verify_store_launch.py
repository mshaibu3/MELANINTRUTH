from __future__ import annotations

import argparse
import hashlib
import json
import re
import struct
from datetime import datetime
from pathlib import Path
from urllib.parse import urlparse


MOBILE = Path(__file__).resolve().parents[1]
REPO = Path(__file__).resolve().parents[4]
STORE = REPO / "docs/mobile/store"
APP_ID = "com.hakilixlabs.melanintruth"
REQUIRED_APPROVALS = (
    "scientific_governance",
    "security",
    "privacy",
    "release_manager",
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def display_path(path: Path) -> str:
    try:
        return str(path.relative_to(REPO))
    except ValueError:
        return str(path)


def read(path: Path) -> str:
    require(path.is_file(), f"missing required file: {display_path(path)}")
    return path.read_text(encoding="utf-8")


def load_json(path: Path) -> dict:
    try:
        value = json.loads(read(path))
    except json.JSONDecodeError as error:
        raise SystemExit(f"invalid JSON in {display_path(path)}: {error}") from error
    require(isinstance(value, dict), f"{display_path(path)} must contain an object")
    return value


def png_dimensions(path: Path) -> tuple[int, int, int]:
    require(path.is_file(), f"missing PNG asset: {path.relative_to(REPO)}")
    with path.open("rb") as handle:
        header = handle.read(26)
    require(header[:8] == b"\x89PNG\r\n\x1a\n", f"{path.name} is not a PNG")
    require(header[12:16] == b"IHDR", f"{path.name} has no PNG IHDR")
    width, height = struct.unpack(">II", header[16:24])
    colour_type = header[25]
    return width, height, colour_type


def require_png(path: Path, width: int, height: int, opaque: bool = True) -> None:
    actual_width, actual_height, colour_type = png_dimensions(path)
    require(
        (actual_width, actual_height) == (width, height),
        f"{path.relative_to(REPO)} must be {width}x{height}",
    )
    if opaque:
        require(
            colour_type not in (4, 6),
            f"{path.relative_to(REPO)} must not contain an alpha channel",
        )


def current_version() -> str:
    match = re.search(
        r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+\s*$",
        read(MOBILE / "pubspec.yaml"),
        re.MULTILINE,
    )
    require(match is not None, "pubspec.yaml needs a semantic version and build number")
    return match.group(1)


def valid_https_url(value: str) -> bool:
    parsed = urlparse(value)
    return (
        parsed.scheme == "https"
        and bool(parsed.netloc)
        and "example." not in parsed.netloc
        and parsed.hostname not in {"localhost", "127.0.0.1"}
    )


def valid_timestamp(value: str) -> bool:
    try:
        datetime.fromisoformat(value.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return False
    return value.endswith("Z") or "+" in value


def verify_listing() -> None:
    listing = load_json(STORE / "listing.json")
    require(listing.get("application_id") == APP_ID, "store application ID is wrong")
    require(listing.get("bundle_id") == APP_ID, "store bundle ID is wrong")
    limitation = (
        "This is an estimated visible skin appearance under standardised lighting "
        "assumptions, not an exact biological melanin measurement."
    )
    require(
        listing.get("scientific_limitation") == limitation,
        "store scientific limitation must remain exact",
    )
    screenshot_policy = listing.get("store_screenshot_policy", {})
    require(
        screenshot_policy.get("generated_mockups_allowed") is False,
        "generated store screenshots must be prohibited",
    )
    require(
        screenshot_policy.get("raw_user_images_allowed") is False,
        "raw user images must be prohibited from store screenshots",
    )

    required_text = (
        STORE / "android/en-GB/title.txt",
        STORE / "android/en-GB/short-description.txt",
        STORE / "android/en-GB/full-description.txt",
        STORE / "android/en-GB/release-notes.txt",
        STORE / "ios/en-GB/name.txt",
        STORE / "ios/en-GB/subtitle.txt",
        STORE / "ios/en-GB/description.txt",
        STORE / "ios/en-GB/keywords.txt",
        STORE / "ios/en-GB/promotional-text.txt",
        STORE / "ios/en-GB/release-notes.txt",
    )
    limits = {
        "android/en-GB/title.txt": 30,
        "android/en-GB/short-description.txt": 80,
        "android/en-GB/full-description.txt": 4000,
        "ios/en-GB/name.txt": 30,
        "ios/en-GB/subtitle.txt": 30,
        "ios/en-GB/description.txt": 4000,
        "ios/en-GB/keywords.txt": 100,
        "ios/en-GB/promotional-text.txt": 170,
    }
    for relative, limit in limits.items():
        value = read(STORE / relative).strip()
        require(value, f"{relative} must not be empty")
        require(len(value) <= limit, f"{relative} exceeds its {limit}-character limit")
    copy = "\n".join(read(path) for path in required_text)
    for unsafe in (
        "fix your skin",
        "flawless skin",
        "perfect complexion",
        "beautify your skin",
        "skin whitening treatment",
        "skin bleaching",
    ):
        require(unsafe not in copy.lower(), f"unsafe store claim found: {unsafe}")
    require(
        "does not measure exact biological melanin" in copy,
        "store copy must disclose the scientific limitation",
    )
    require(
        "does not apply a beauty filter" in copy,
        "store copy must disclose the no-beautification boundary",
    )


def verify_brand_assets() -> None:
    require_png(STORE / "assets/app-icon-master.png", 1024, 1024)
    require_png(STORE / "assets/google-play/icon-512.png", 512, 512)
    require_png(STORE / "assets/google-play/feature-graphic-1024x500.png", 1024, 500)
    require_png(
        MOBILE / "ios/Runner/Assets.xcassets/AppIcon.appiconset/"
        "Icon-App-1024x1024@1x.png",
        1024,
        1024,
    )
    require_png(
        MOBILE / "android/app/src/main/res/drawable-nodpi/launch_image.png",
        256,
        256,
    )
    ios_launch = MOBILE / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
    for name, size in (
        ("LaunchImage.png", 180),
        ("LaunchImage@2x.png", 360),
        ("LaunchImage@3x.png", 540),
    ):
        require_png(ios_launch / name, size, size)
    android_launch = read(
        MOBILE / "android/app/src/main/res/drawable/launch_background.xml"
    )
    require("@drawable/launch_image" in android_launch, "Android launch mark is missing")
    ios_storyboard = read(MOBILE / "ios/Runner/Base.lproj/LaunchScreen.storyboard")
    require(
        'image="LaunchImage"' in ios_storyboard,
        "iOS launch mark is missing",
    )


def verify_templates() -> None:
    approval = load_json(STORE / "phase9-release-approval.template.json")
    require(
        approval.get("status") == "pending_external_approval",
        "committed approval template must remain pending",
    )
    evidence = load_json(STORE / "phase9-physical-device-evidence.template.json")
    require(
        evidence.get("status") == "pending_external_execution",
        "committed device evidence template must remain pending",
    )
    records = evidence.get("records", [])
    require(len(records) >= 4, "device evidence needs two Android and two iOS profiles")
    platforms = {record.get("platform") for record in records}
    require(platforms == {"android", "ios"}, "device evidence needs both platforms")
    for record in records:
        require(record.get("scenarios"), "device record has no required scenarios")
        require(
            set(record["scenarios"].values()) == {"pending"},
            "committed device scenarios must remain pending",
        )


def verify_workflow() -> None:
    workflow = read(REPO / ".github/workflows/store-release.yml")
    for token in (
        "workflow_dispatch:",
        "environment: mobile-store-production",
        "verify_store_launch.py --mode controls",
        "--mode submission",
        "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_BASE64",
        "APP_STORE_CONNECT_KEY_ID",
        "APP_STORE_CONNECT_ISSUER_ID",
        "APP_STORE_CONNECT_PRIVATE_KEY_BASE64",
        "STORE_RELEASE_APPROVAL_JSON_BASE64",
        "PHYSICAL_DEVICE_EVIDENCE_JSON_BASE64",
        "STORE_SCREENSHOTS_ZIP_BASE64",
        "xcrun altool --validate-app",
        "xcrun altool --upload-app",
        "publish_google_play.py",
        "native-release-gate",
    ):
        require(token in workflow, f"store workflow is missing {token}")
    require(
        "permissions:\n  contents: read" in workflow,
        "store workflow must default to read-only permissions",
    )
    require("timeout-minutes:" in workflow, "store jobs must be time bounded")
    require(
        "cancel-in-progress: false" in workflow,
        "production store delivery must not cancel an active release",
    )


def verify_submission(
    approval_path: Path,
    evidence_path: Path,
    screenshots_path: Path,
    commit: str,
    release_version: str,
    production_api_base_url: str,
    privacy_policy_url: str,
    support_url: str,
) -> None:
    require(release_version == current_version(), "release version must match pubspec.yaml")
    require(re.fullmatch(r"[0-9a-f]{40}", commit) is not None, "commit must be a SHA-1")
    for name, value in (
        ("production_api_base_url", production_api_base_url),
        ("privacy_policy_url", privacy_policy_url),
        ("support_url", support_url),
    ):
        require(valid_https_url(value), f"{name} must be a non-placeholder HTTPS URL")

    evidence_bytes = evidence_path.read_bytes()
    evidence_digest = hashlib.sha256(evidence_bytes).hexdigest()
    evidence = load_json(evidence_path)
    require(evidence.get("status") == "passed", "physical-device evidence is not passed")
    require(evidence.get("build_commit") == commit, "device evidence commit mismatch")
    require(
        evidence.get("release_version") == release_version,
        "device evidence version mismatch",
    )
    records = evidence.get("records", [])
    require(len(records) >= 4, "physical-device evidence is incomplete")
    for record in records:
        for field in (
            "platform",
            "device_profile",
            "device_model",
            "os_version",
            "tester",
            "timestamp_utc",
            "evidence_uri",
        ):
            require(record.get(field), f"device evidence is missing {field}")
        require(valid_timestamp(record["timestamp_utc"]), "invalid device timestamp")
        require(
            valid_https_url(record["evidence_uri"]),
            "device evidence URI must be a non-placeholder HTTPS URL",
        )
        scenarios = record.get("scenarios", {})
        require(scenarios, "device evidence record has no scenarios")
        require(
            set(scenarios.values()) == {"pass"},
            "every physical-device scenario must pass",
        )

    approval = load_json(approval_path)
    require(approval.get("status") == "approved", "release approval is not approved")
    require(approval.get("build_commit") == commit, "release approval commit mismatch")
    require(
        approval.get("release_version") == release_version,
        "release approval version mismatch",
    )
    require(
        approval.get("production_api_base_url") == production_api_base_url,
        "approved production API URL mismatch",
    )
    require(
        approval.get("privacy_policy_url") == privacy_policy_url,
        "approved privacy URL mismatch",
    )
    require(
        approval.get("support_url") == support_url,
        "approved support URL mismatch",
    )
    require(
        approval.get("physical_device_evidence_sha256") == evidence_digest,
        "approved device evidence digest mismatch",
    )
    for name in REQUIRED_APPROVALS:
        record = approval.get(name, {})
        require(record.get("approved") is True, f"{name} approval is missing")
        require(record.get("approver"), f"{name} approver is missing")
        require(
            valid_timestamp(record.get("timestamp_utc", "")),
            f"{name} approval timestamp is invalid",
        )

    for platform in ("android", "ios"):
        directory = screenshots_path / platform
        images = [
            path
            for path in directory.glob("*")
            if path.suffix.lower() in {".png", ".jpg", ".jpeg"}
        ]
        require(
            len(images) >= 2,
            f"{platform} requires at least two approved real-UI screenshots",
        )
        for image in images:
            require(image.stat().st_size > 0, f"{image.name} is empty")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("controls", "submission"), required=True)
    parser.add_argument("--approval")
    parser.add_argument("--evidence")
    parser.add_argument("--screenshots")
    parser.add_argument("--commit")
    parser.add_argument("--release-version")
    parser.add_argument("--production-api-base-url")
    parser.add_argument("--privacy-policy-url")
    parser.add_argument("--support-url")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    verify_listing()
    verify_brand_assets()
    verify_templates()
    verify_workflow()
    if args.mode == "submission":
        required = {
            "approval": args.approval,
            "evidence": args.evidence,
            "screenshots": args.screenshots,
            "commit": args.commit,
            "release_version": args.release_version,
            "production_api_base_url": args.production_api_base_url,
            "privacy_policy_url": args.privacy_policy_url,
            "support_url": args.support_url,
        }
        missing = [name for name, value in required.items() if not value]
        require(not missing, f"missing submission inputs: {', '.join(missing)}")
        verify_submission(
            Path(args.approval),
            Path(args.evidence),
            Path(args.screenshots),
            args.commit,
            args.release_version,
            args.production_api_base_url,
            args.privacy_policy_url,
            args.support_url,
        )
    print(f"Phase 9 store-launch {args.mode} policy verified.")


if __name__ == "__main__":
    main()
