from app.schemas.common import BaseModel, Field

if BaseModel is object:

    class UploadRequest(dict):
        pass

    class UploadCompleteRequest(dict):
        pass
else:

    class UploadRequest(BaseModel):
        content_type: str = Field(..., examples=["image/jpeg"])
        size_bytes: int = Field(gt=0, le=26_214_400)
        checksum_sha256: str = Field(..., min_length=64, max_length=64)
        width: int | None = Field(default=None, ge=1, le=20_000)
        height: int | None = Field(default=None, ge=1, le=20_000)
        camera_name: str | None = Field(default=None, max_length=256)
        lens_direction: str | None = Field(default=None, max_length=32)
        resolution_preset: str | None = Field(default=None, max_length=32)
        captured_at: str | None = Field(default=None, max_length=64)
        is_at_least_4k: bool | None = None
        aspect_ratio: str | None = Field(default=None, max_length=16)
        crop_applied: bool | None = None
        source_width: int | None = Field(default=None, ge=1, le=20_000)
        source_height: int | None = Field(default=None, ge=1, le=20_000)

    class UploadCompleteRequest(UploadRequest):
        upload_id: str = Field(..., min_length=8, max_length=128)
        idempotency_key: str = Field(..., min_length=16, max_length=256)
