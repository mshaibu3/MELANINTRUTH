from __future__ import annotations

import argparse
import json
from pathlib import Path


PACKAGE_NAME = "com.hakilixlabs.melanintruth"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--credentials", type=Path, required=True)
    parser.add_argument("--aab", type=Path, required=True)
    parser.add_argument("--metadata", type=Path, required=True)
    parser.add_argument("--screenshots", type=Path, required=True)
    parser.add_argument("--track", choices=("internal", "production"), required=True)
    parser.add_argument(
        "--release-status",
        choices=("draft", "completed"),
        required=True,
    )
    parser.add_argument("--release-name", required=True)
    return parser.parse_args()


def require_file(path: Path) -> None:
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f"required file is missing or empty: {path}")


def publish(args: argparse.Namespace) -> None:
    try:
        from google.oauth2 import service_account
        from googleapiclient.discovery import build
        from googleapiclient.http import MediaFileUpload
    except ImportError as error:
        raise SystemExit(
            "google-api-python-client and google-auth are required"
        ) from error

    require_file(args.credentials)
    require_file(args.aab)
    title = (args.metadata / "title.txt").read_text(encoding="utf-8").strip()
    short_description = (
        args.metadata / "short-description.txt"
    ).read_text(encoding="utf-8").strip()
    full_description = (
        args.metadata / "full-description.txt"
    ).read_text(encoding="utf-8").strip()
    release_notes = (
        args.metadata / "release-notes.txt"
    ).read_text(encoding="utf-8").strip()
    screenshot_paths = sorted(
        path
        for path in args.screenshots.glob("*")
        if path.suffix.lower() in {".png", ".jpg", ".jpeg"}
    )
    if len(screenshot_paths) < 2:
        raise SystemExit("at least two Android screenshots are required")

    credentials_info = json.loads(args.credentials.read_text(encoding="utf-8"))
    credentials = service_account.Credentials.from_service_account_info(
        credentials_info,
        scopes=["https://www.googleapis.com/auth/androidpublisher"],
    )
    service = build(
        "androidpublisher",
        "v3",
        credentials=credentials,
        cache_discovery=False,
    )
    edit = service.edits().insert(packageName=PACKAGE_NAME, body={}).execute()
    edit_id = edit["id"]
    try:
        service.edits().listings().update(
            packageName=PACKAGE_NAME,
            editId=edit_id,
            language="en-GB",
            body={
                "title": title,
                "shortDescription": short_description,
                "fullDescription": full_description,
            },
        ).execute()
        bundle = service.edits().bundles().upload(
            packageName=PACKAGE_NAME,
            editId=edit_id,
            media_body=MediaFileUpload(
                str(args.aab),
                mimetype="application/octet-stream",
                resumable=True,
            ),
        ).execute()
        version_code = str(bundle["versionCode"])

        image_sets = {
            "icon": [
                args.metadata.parents[1] / "assets/google-play/icon-512.png"
            ],
            "featureGraphic": [
                args.metadata.parents[1]
                / "assets/google-play/feature-graphic-1024x500.png"
            ],
            "phoneScreenshots": screenshot_paths,
        }
        for image_type, paths in image_sets.items():
            service.edits().images().deleteall(
                packageName=PACKAGE_NAME,
                editId=edit_id,
                language="en-GB",
                imageType=image_type,
            ).execute()
            for path in paths:
                require_file(path)
                service.edits().images().upload(
                    packageName=PACKAGE_NAME,
                    editId=edit_id,
                    language="en-GB",
                    imageType=image_type,
                    media_body=MediaFileUpload(str(path), resumable=True),
                ).execute()

        service.edits().tracks().update(
            packageName=PACKAGE_NAME,
            editId=edit_id,
            track=args.track,
            body={
                "track": args.track,
                "releases": [
                    {
                        "name": args.release_name,
                        "versionCodes": [version_code],
                        "status": args.release_status,
                        "releaseNotes": [
                            {"language": "en-GB", "text": release_notes}
                        ],
                    }
                ],
            },
        ).execute()
        service.edits().commit(
            packageName=PACKAGE_NAME,
            editId=edit_id,
        ).execute()
    except Exception:
        try:
            service.edits().delete(
                packageName=PACKAGE_NAME,
                editId=edit_id,
            ).execute()
        except Exception:
            pass
        raise
    print(
        f"Google Play edit committed for {PACKAGE_NAME}; "
        f"track={args.track}; status={args.release_status}."
    )


def main() -> None:
    publish(parse_args())


if __name__ == "__main__":
    main()
