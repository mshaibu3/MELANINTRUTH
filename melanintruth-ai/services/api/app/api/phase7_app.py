from __future__ import annotations

from typing import Any

from app.api.phase3_app import ApiApplication
from app.backend.errors import (
    AuthorizationError,
    ConsentRequiredError,
    ConflictError,
    NotFoundError,
    ValidationError,
)
from app.core.errors import structured_error


class Phase7ApiApplication(ApiApplication):
    """Release-candidate API behavior with expiring, idempotent upload tickets."""

    @staticmethod
    def _validate_capture_metadata(payload: dict[str, Any]) -> None:
        """Reject an explicitly non-professional native capture.

        Legacy integrations may omit metadata, but once a client supplies
        camera dimensions the API validates the declared 4K boundary too.
        The ingest pipeline must still verify encoded pixels server-side before
        production activation; this gate prevents an honest client from being
        silently downgraded.
        """
        width = payload.get("width")
        height = payload.get("height")
        declared_4k = payload.get("is_at_least_4k")
        if declared_4k is False:
            raise ValidationError("professional capture must be at least 3840x2160")
        if width is None or height is None:
            return
        try:
            long_side = max(int(width), int(height))
            short_side = min(int(width), int(height))
        except (TypeError, ValueError) as exc:
            raise ValidationError("capture dimensions must be integers") from exc
        if long_side < 3840 or short_side < 2160:
            raise ValidationError("professional capture must be at least 3840x2160")

        aspect = payload.get("aspect_ratio")
        if aspect is not None and aspect not in {"original", "4:3", "9:16"}:
            raise ValidationError("capture aspect ratio must be original, 4:3, or 9:16")
        if aspect in {"4:3", "9:16"}:
            actual_ratio = long_side / short_side
            target_ratio = 4 / 3 if aspect == "4:3" else 16 / 9
            if abs(actual_ratio - target_ratio) > 0.01:
                raise ValidationError("capture dimensions do not match the declared aspect ratio")

        if payload.get("crop_applied") is True:
            source_width = payload.get("source_width")
            source_height = payload.get("source_height")
            if source_width is None or source_height is None:
                raise ValidationError("cropped capture requires source dimensions")
            try:
                source_pixels = int(source_width) * int(source_height)
            except (TypeError, ValueError) as exc:
                raise ValidationError("source dimensions must be integers") from exc
            if source_pixels < int(width) * int(height):
                raise ValidationError("crop source cannot contain fewer pixels than output")

    def upload_request(
        self,
        access_token: str,
        payload: dict[str, Any],
    ) -> tuple[int, dict[str, Any]]:
        user = self.current_user(access_token)
        try:
            self._validate_capture_metadata(payload)
            ticket = self.services.images.request_upload(
                user.id,
                payload["content_type"],
                payload["size_bytes"],
                payload["checksum_sha256"],
            )
            return 201, {
                "upload_id": ticket.upload_id,
                "upload_url": ticket.upload_url,
                "checksum_sha256": ticket.checksum_sha256,
                "expires_at": ticket.expires_at.isoformat(),
                "idempotency_key": ticket.idempotency_key,
            }
        except AuthorizationError as exc:
            return 403, structured_error("CONSENT_REQUIRED", str(exc))
        except ValidationError as exc:
            return 422, structured_error("VALIDATION_ERROR", str(exc))

    def upload_complete(
        self,
        access_token: str,
        payload: dict[str, Any],
    ) -> tuple[int, dict[str, Any]]:
        user = self.current_user(access_token)
        try:
            self._validate_capture_metadata(payload)
            image, created = self.services.images.complete_upload_ticket(
                user.id,
                upload_id=payload["upload_id"],
                idempotency_key=payload["idempotency_key"],
                content_type=payload["content_type"],
                size_bytes=payload["size_bytes"],
                checksum_sha256=payload["checksum_sha256"],
            )
            return (201 if created else 200), {
                "image_id": image.id,
                "status": image.status,
                "upload_id": payload["upload_id"],
                "idempotent_replay": not created,
            }
        except ConsentRequiredError as exc:
            return 403, structured_error("CONSENT_REQUIRED", str(exc))
        except AuthorizationError as exc:
            return 403, structured_error("UPLOAD_KEY_INVALID", str(exc))
        except NotFoundError as exc:
            return 404, structured_error("UPLOAD_NOT_FOUND", str(exc))
        except ConflictError as exc:
            return 409, structured_error("UPLOAD_METADATA_CONFLICT", str(exc))
        except ValidationError as exc:
            message = str(exc)
            if "expired" in message.lower():
                return 410, structured_error("UPLOAD_EXPIRED", message)
            return 422, structured_error("VALIDATION_ERROR", message)

    def openapi_contract(self) -> dict[str, Any]:
        contract = super().openapi_contract()
        contract["info"]["version"] = "0.7.0"
        schemas = contract["components"]["schemas"]
        schemas["UploadTicketResponse"] = {
            "type": "object",
            "required": [
                "upload_id",
                "upload_url",
                "checksum_sha256",
                "expires_at",
                "idempotency_key",
            ],
            "properties": {
                "upload_id": {"type": "string"},
                "upload_url": {"type": "string", "format": "uri"},
                "checksum_sha256": {"type": "string"},
                "expires_at": {"type": "string", "format": "date-time"},
                "idempotency_key": {"type": "string"},
            },
        }
        schemas["UploadCompleteRequest"] = {
            "type": "object",
            "required": [
                "upload_id",
                "idempotency_key",
                "content_type",
                "size_bytes",
                "checksum_sha256",
            ],
        }
        return contract
