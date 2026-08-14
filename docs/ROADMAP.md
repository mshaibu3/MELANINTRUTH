# Roadmap

## Completed

* Phase 1 foundation scaffold.
* Phase 2 backend hardening domain services for auth, consent, image upload, analysis lifecycle, rendering lifecycle, safety gate, audit, privacy, and governance.
* Phase 3 API-facing integration with SQLite-backed repositories, structured API errors, OpenAPI contract metadata, persistent lifecycle records, and API integration tests.
* Phase 3.5 FastAPI route factory, Pydantic schemas, normalized SQL schema specs, PostgreSQL-ready Alembic migrations, and OpenAPI tests.
* Phase 3.6 dependency-enabled Docker/CI path, pinned API dependencies, FastAPI TestClient coverage, concrete SQLModel models, repository adapters, and OpenAPI export.
* Phase 3.7 runtime repository verification and production fail-fast configuration.
* Phase 3.8 no-skip FastAPI CI, SQL-backed reads, required-table migration verification, and tenant-safe redaction.
* Phase 3.9 SQL-read completion and dependency-light regression coverage.

## Phase 3.10 — dependency-enabled CI proof gate completed

On 2026-07-10 UTC, commit `6458f1591fbaedd46316b2468d6b18e49ec4557f` passed both required GitHub Actions workflows:

* `api-integration` run `29109587040` completed successfully with dependency installation, Alembic migration, migration verification, no-skip FastAPI tests, OpenAPI generation, OpenAPI validation, zero OpenAPI drift, and PostgreSQL-compatible repository verification.
* `ci` run `29109587214` completed successfully with installation, linting, backend tests, and AI safety tests.

## Phase 4 — consent-first mobile foundation completed

Commit `85339451e4c69c22818035373cae6b34d20a4ae1` passed `ci`, `api-integration`, and `mobile-ci` on 2026-07-10 UTC. Phase 4 delivered onboarding, independent consent, quality gating, governed results, privacy controls, and strict Flutter CI.

## Phase 5 — mobile production integration completed

Commit `8855ffc4bdbd8e83e499089ca5c82654ec950a8d` passed post-merge `ci` run `29116800297`, `mobile-ci` run `29116800314`, and `api-integration` run `29116800346`. Phase 5 delivered:

* native camera capture through `image_picker`;
* JPEG/PNG and 10 MB limits plus local SHA-256 checksums;
* authenticated signed-upload request, HTTPS binary PUT, upload completion, and analysis creation;
* bounded retry only for the idempotent binary PUT;
* platform secure storage for refresh token and session ID, with access tokens retained in memory;
* refresh-token rotation, invalid-session clearing, and server-side consent revalidation;
* gateway and controller tests covering transport order, bytes, checksum headers, retry, session restoration, and privacy deletion.

## Phase 6 — native release hardening

Phase 6 closes the generated-platform and native-build gap while retaining a strict no-store-release boundary:

* commit canonical Android and iOS Flutter projects;
* use the stable package and bundle identity `com.hakilixlabs.melanintruth`;
* declare camera use explicitly and prohibit arbitrary or cleartext network transport;
* disable Android application backup and remove the generated debug-key release-signing fallback;
* support secret-backed Android signing without committing keystores or credentials;
* fail closed in release builds when `MELANINTRUTH_API_BASE_URL` is absent or non-HTTPS;
* emit only allow-listed, non-identifying lifecycle telemetry;
* verify native configuration in code;
* build unsigned Android and iOS release artifacts in CI;
* execute consent and accessibility smoke coverage on an Android emulator.

## Phase 6 release boundary

Phase 6 proves reproducible unsigned native builds and emulator-level acceptance. It does not claim App Store or Play Store readiness until production signing credentials, store entitlements, final icons/launch assets, environment-specific endpoints, physical camera and permission-denial tests, accessibility review on real devices, privacy declarations, and release-candidate approval are completed and recorded.

## Phase 7 — release-candidate controls completed

On 2026-07-11 UTC, commit `654fad543509b381b624d13a80d6337c790b2153` passed the complete Phase 7 acceptance matrix:

* `ci` run `29165595382`;
* `api-integration` run `29165595374`;
* `mobile-ci` run `29165595370`;
* `mobile-native-ci` run `29165595379`;
* `release-candidate` run `29165595371`.

Phase 7 delivered:

* protected Android and iOS signing workflows using the `mobile-release` environment and fail-closed credential checks;
* server-issued upload identifiers, expiry timestamps, idempotency keys, replay-safe completion, and mobile recovery from expired upload tickets;
* OpenAPI `0.7.0` coverage and updated API integration tests for the release-candidate upload contract;
* an Apple privacy manifest, Google Play data-safety declaration, physical-device evidence matrix, and release-governance policy verification;
* reproducible unsigned Android and iOS release artifacts;
* a deterministic API 34 Android ATD smoke lane that installs and boots its device explicitly, runs consent and accessibility integration coverage, captures diagnostics, and fails closed.

## Phase 7 release boundary

Phase 7 accepts the repository's release-candidate controls. It does not claim that MELANINTRUTH has been signed, submitted, approved, or released through the Apple App Store or Google Play. Store release remains blocked until production signing credentials are configured in the protected environment, an authorised release approval is recorded, environment-specific production endpoints and store assets are finalised, and the required physical-device evidence is completed and approved.

## Phase 8 — professional native camera capture

Phase 8 replaces picker-only production capture with a professional native mobile
camera experience while retaining every consent, privacy, and no-beautification
control:

* use the Flutter `camera` controller and an in-app native live preview;
* default to the rear camera and allow an explicit front/rear lens switch;
* request the device's highest supported capture resolution;
* validate the dimensions encoded in the captured JPEG or PNG and require at
  least 3840×2160 pixels, in either orientation;
* accept captures up to 25 MB, compute SHA-256 locally, and transmit the
  original image bytes without a beauty filter or identity-changing transform;
* attach capture dimensions, camera, lens, preset, timestamp, and 4K status to
  the governed upload record;
* enforce the same professional-capture metadata at the API boundary;
* show safe, actionable errors for permission denial, cancellation, unsupported
  files, unreadable dimensions, insufficient resolution, and unavailable
  cameras.

The maximum-resolution request is device-dependent. Phase 8 does not claim that
every phone sensor can produce 4K still images; unsupported devices fail closed
with clear guidance instead of upscaling or fabricating image detail.

Phase 8 was accepted on 2026-07-26 UTC at merge commit
`c934297adff688ad468bb5a42ac7be3f76259887`. Post-merge `ci`,
`api-integration`, `mobile-ci`, `mobile-native-ci`, and `release-candidate`
all passed.

## Phase 9 — guarded store launch

Phase 9 adds the production store-delivery boundary:

* final opaque Android and iOS application icons and Google Play feature art;
* truthful English (UK) App Store and Google Play listing metadata;
* a protected `mobile-store-production` environment;
* exact-commit release approval and physical-device evidence verification;
* signed Android App Bundle delivery through the Google Play Developer API;
* signed iOS IPA validation, upload, metadata and screenshot delivery;
* optional review submission and automatic release only after explicit approval;
* fail-closed production API, privacy URL, support URL, screenshot, credential,
  device-evidence and approval requirements.

Phase 9 implementation acceptance means `store_delivery_controls_ready`. Public
release remains an external state that requires protected credentials, passing
physical-device evidence, authorised approvals, successful store delivery,
store review and store approval.

## Phase 10 — adaptive native lighting acquisition

Phase 10 replaces the production camera's manual lighting simulation with live
native-frame luminance measurement and conservative sensor metering:

* centre-weighted exposure for the person in the capture guide;
* low-light, backlight and clipped-highlight detection;
* bounded and smoothed sensor exposure compensation;
* tap-to-focus plus tap-to-meter;
* an explicit manual exposure override within device-reported limits;
* real-time capture guidance without race or ethnicity inference; and
* no post-capture whitening, lightening, smoothing or identity alteration.

Phase 10 cannot claim physical iPhone installation until a registered iPhone
is installed from macOS/Xcode with protected Apple signing credentials and the
result is recorded in the physical-device evidence matrix.

## Phase 11 — on-device person-aware metering

Phase 11 separates a detected human region from nearby dark objects before
metering exposure:

* bundled on-device face detection with pose-landmark fallback;
* face/head/upper-body regions that are never persisted or uploaded;
* person-region luminance, shadow, highlight and contrast evidence;
* automatic native focus/exposure metering on the person;
* deliberate tap override for multi-person and difficult scenes;
* rejection of low-confidence furniture-like pose noise; and
* explicit no-recognition, no-race-inference and no-pixel-transformation rules.

Phase 11 does not claim recovery of colour or detail that the sensor did not
record. Physical-device evidence across deep skin, dark furniture, bright
screens, windows, direct sun and low neutral light remains required.

## Phase 12 — aspect framing and dynamic-range-aware capture

Phase 12 adds real 4:3 and 9:16 camera composition while retaining the
maximum-resolution native still as the crop source. Framing is geometric only;
no skin-tone, colour, texture, facial, or generative edit is permitted. Crop
metadata records source and output dimensions, and professional capture still
fails closed below the 4K detail threshold rather than upscaling.

Person-aware acquisition now measures scene and person-region luminance
percentiles to distinguish direct sunlight, mixed sun/shadow, strong
backlight, detailed open shade and true dark-room detail loss. Highlight
protection responds faster than shadow lifting, while backlight compensation
is capped to avoid destroying the bright part of the scene.

Phase 12 remains bounded by the phone sensor. It does not claim HDR fusion or
recovery of clipped highlights, crushed shadows, or colour never recorded by
the device.
