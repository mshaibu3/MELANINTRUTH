# Acceptance Criteria

Phase 3.5 acceptance requires:

* FastAPI route factory defines concrete route decorators for auth, consent, images, analysis, renders, privacy, and governance.
* Pydantic schemas exist for public request and response contracts when dependencies are installed, with dependency-light fallbacks for constrained test environments.
* OpenAPI contract includes required public paths and bearer-auth metadata.
* Normalized database table specs and postgres-ready Alembic migration cover users, sessions, consent, images, analysis, renders, safety reports, audit, privacy, governance, datasets, bias reports, and incidents.
* Existing dependency-light tests continue to pass.
* API contract tests verify required paths and normalized table coverage.

## Phase 3.6 acceptance

* FastAPI TestClient tests exist and are skipped only when FastAPI is unavailable locally.
* Docker and CI paths install the real dependency set.
* Concrete SQLModel models exist for core aggregates.
* SQLModel repository adapter mirrors Phase 2 writes into SQL tables when dependencies are installed.
* `docs/api/openapi.json` is generated and committed.

## Phase 3.7 acceptance criteria

* The FastAPI app starts through `app.main:app` with secure headers, CORS from settings, structured error envelopes, and bearer auth in OpenAPI.
* Analysis and render API responses preserve the exact scientific limitation statement and include confidence, uncertainty, quality, and safety metadata.
* SQLModel runtime repositories persist core aggregates when a SQL session is available and retain tenant/user redaction guarantees.
* PostgreSQL migrations run from Alembic metadata in CI before dependency-enabled API tests.

## Phase 3.8 acceptance criteria

* CI must run `make api-install`, `make api-migrate`, `make migration-verify`, `make api-test`, `make api-openapi`, `make openapi-check`, `git diff --exit-code docs/api/openapi.json`, and `make test-postgres-real` against PostgreSQL.
* `REQUIRE_FASTAPI_TESTS=1` converts missing FastAPI dependencies into failures, preventing accidental skipped API coverage in CI.
* SQLModel repositories provide read and write helpers for core aggregates and return redacted image/session views.
* Production startup must not fall back to memory or SQLite repositories.

## Phase 3.9 acceptance status

* Dependency-light lint, backend, AI, API-service, migration-smoke, OpenAPI, and PostgreSQL-compatible tests must pass locally.
* `REQUIRE_FASTAPI_TESTS=1 make api-test` must fail in constrained environments without FastAPI and pass without skips in dependency-enabled CI.
* Backend production readiness is not accepted until dependency installation, Alembic migration, migration verification, OpenAPI drift protection, and PostgreSQL-backed tests pass in CI.

## Phase 3.10 backend unlock criteria — satisfied

* `.github/workflows/api-integration.yml` passed with PostgreSQL on 2026-07-10 UTC as run `29109587040` for commit `6458f1591fbaedd46316b2468d6b18e49ec4557f`.
* The run proved dependency installation, Alembic migration, migration verification, no-skip FastAPI coverage, OpenAPI generation and validation, zero OpenAPI drift, and PostgreSQL-compatible repository verification.
* The general `ci` workflow also passed as run `29109587214` for the same commit.

## Phase 4 mobile acceptance criteria — satisfied

* `.github/workflows/mobile-ci.yml` passes `flutter pub get`, strict Dart formatting, `flutter analyze`, and all Flutter tests without skips.
* The first-run flow displays the exact scientific limitation before capture or analysis.
* Image-processing and cloud-processing consent are required and independently represented; model-improvement consent remains optional and off by default.
* No screen or gateway path claims exact biological melanin measurement, beauty enhancement, whitening, lightening, smoothing, reshaping, or identity alteration.
* Phase 4 access credentials remain memory-only and are never logged.
* Capture-quality logic rejects underexposed, overexposed, and unstable conditions before analysis.
* Results include confidence, uncertainty, lighting quality, capture quality, explanation, limitation language, and explicit no-filter status.
* Privacy controls expose data-export and data-deletion requests, and deletion clears the local session and consent state.
* Widget and controller tests cover the consent-first happy path, unsafe capture rejection, optional model-improvement consent, and deletion-state clearing.

## Phase 5 mobile production-integration acceptance criteria — satisfied

* Native capture uses the platform camera picker and surfaces cancellation or denied permission without fabricating image bytes.
* Only JPEG or PNG captures of 10 MB or less are accepted, and every capture is assigned a SHA-256 checksum before transport.
* Production API base URLs require HTTPS, except explicit emulator/local-development hosts.
* The upload path follows the backend contract exactly: authenticated upload request, HTTPS binary PUT, authenticated upload completion, then authenticated analysis creation.
* The signed binary PUT is the only automatically retried state in the upload lifecycle; retries are bounded and limited to transport, timeout, rate-limit, and server failures.
* Access tokens remain memory-only. Refresh token and session ID are persisted through platform secure storage, rotated through `/auth/refresh`, and cleared after privacy deletion or invalid refresh.
* Restored sessions are not admitted to the home screen until required image-processing and cloud-processing consent are revalidated through `/consent`.
* Gateway tests verify request ordering, raw bytes, checksum headers, bounded retry, refresh rotation, consent revalidation, HTTPS enforcement, and deletion-state clearing.
* Post-merge commit `8855ffc4bdbd8e83e499089ca5c82654ec950a8d` passed `ci`, `mobile-ci`, and `api-integration`.

## Phase 6 native release-hardening acceptance criteria

Phase 6 is accepted only when all of the following are true:

* Canonical Android and iOS platform projects are committed and use `com.hakilixlabs.melanintruth` as the production identity.
* Android declares CAMERA and INTERNET permissions, disables application backup, blocks cleartext traffic, enables release shrinking, and contains no release fallback to the debug signing key.
* Android release signing is read only from an ignored `key.properties` file and no keystore or signing secret is committed.
* iOS includes a precise camera usage description, blocks arbitrary network loads, declares only exempt encryption, and targets iOS 15.5 or later for on-device ML Kit person localization.
* Release-mode application startup fails closed when `MELANINTRUTH_API_BASE_URL` is absent, malformed, or non-HTTPS; it must never silently enter preview mode.
* Telemetry accepts only allow-listed coarse lifecycle fields and rejects tokens, signed URLs, checksums, raw bytes, and user identifiers.
* `tool/verify_native_config.py` passes against the committed native configuration.
* `mobile-ci` passes formatting, static analysis, and all unit/widget/controller/gateway tests.
* `mobile-native-ci` builds unsigned Android and iOS release artifacts and runs the consent/accessibility smoke test on an Android emulator.
* Existing `ci` and `api-integration` workflows remain green on the same Phase 6 head commit.
* Phase 6 does not claim store-release readiness until production signing, store entitlements, physical-device camera and permission testing, accessibility review, privacy declarations, and release governance approval are recorded.

## Phase 7 release-candidate acceptance criteria — satisfied

Phase 7 release-candidate controls were accepted on 2026-07-11 UTC for commit `654fad543509b381b624d13a80d6337c790b2153`.

* Protected Android and iOS release workflows require the `mobile-release` environment and fail closed when signing credentials, production endpoints, or approval are absent.
* The repository contains no committed signing key, keystore, provisioning profile, certificate, or store credential.
* Upload tickets contain server-issued upload identifiers, expiry timestamps, and idempotency keys; completion is replay-safe and rejects expired, mismatched, or cross-user requests.
* The mobile gateway refreshes an expired upload ticket before transmitting bytes and sends the server-issued idempotency key when completing an upload.
* OpenAPI `0.7.0` documents the Phase 7 upload lifecycle and remains drift-free in dependency-enabled CI.
* Apple privacy-manifest and Google Play data-safety declarations match the implemented data flows and are checked by release policy automation.
* Physical-device evidence requirements are recorded separately and cannot be replaced by emulator results.
* `mobile-native-ci` explicitly installs and boots an API 34 Android ATD, runs the consent and accessibility integration test, captures diagnostics, cleans up the device, and fails closed on any unsuccessful stage.
* The complete same-commit acceptance matrix passed:
  * `ci` run `29165595382`;
  * `api-integration` run `29165595374`;
  * `mobile-ci` run `29165595370`;
  * `mobile-native-ci` run `29165595379`;
  * `release-candidate` run `29165595371`.
* Phase 7 acceptance means `release_candidate_controls_ready`; it does not mean the application is signed, store-submitted, approved, or publicly released.
* Store release remains blocked until protected production signing credentials, authorised release approval, production endpoints and store assets, and required physical-device evidence are completed and recorded.

## Phase 8 professional native-camera acceptance criteria

Phase 8 is accepted only when all of the following are true:

* The production mobile flow uses the Flutter `camera` controller and displays a native live camera preview; it does not route the user through a web interface.
* The rear camera is selected by default and the user can deliberately switch between available rear and front cameras.
* The controller requests `ResolutionPreset.max`, disables audio, and captures the device's original JPEG or PNG bytes without a beauty filter, whitening, smoothing, upscaling, or identity alteration.
* Captured dimensions are read from the encoded image, not trusted from UI claims or caller metadata.
* Professional capture fails closed below 3840×2160 pixels in either orientation, above 25 MB, or when the file is empty, unsupported, corrupt, cancelled, or unavailable.
* The mobile upload request and completion payloads include width, height, camera name, lens direction, resolution preset, capture timestamp, and verified 4K status.
* The API accepts the optional professional metadata, rejects explicitly non-4K professional capture, and does not expose internal storage references.
* Unit and gateway tests cover PNG and JPEG dimension parsing, landscape and portrait 4K acceptance, Full HD rejection, rear-camera default, metadata propagation, and the existing governed upload order.
* `ci`, `api-integration`, `mobile-ci`, and `mobile-native-ci` pass on the same Phase 8 head commit.
* Physical-device validation remains required for each supported handset family because maximum still-image resolution is determined by the device camera and native driver.

Phase 8 was accepted at merge commit
`c934297adff688ad468bb5a42ac7be3f76259887`; all five post-merge workflows
passed.

## Phase 9 guarded store-launch acceptance criteria

Phase 9 implementation is accepted only when:

* `tool/verify_store_launch.py --mode controls` passes in the `store-release`
  workflow.
* Android, iOS and store marketing icons are opaque, correctly sized and
  derived from the approved full-bleed brand master.
* App Store and Google Play listing copy preserves the scientific limitation,
  the no-beautification boundary and the non-diagnostic boundary.
* Store screenshots are required to come from the real native UI and generated
  mockups or raw user images are prohibited.
* Production delivery is available only through the protected
  `mobile-store-production` environment.
* Submission requires a non-placeholder HTTPS API URL, privacy-policy URL and
  support URL.
* Submission requires completed physical-device evidence for the exact commit
  and version, plus an approval record binding the evidence SHA-256.
* Scientific-governance, security, privacy and release-manager approvals are
  named, timestamped and affirmative.
* Google Play delivery uses the exact signed AAB, approved listing assets and
  selected track/status.
* App Store delivery validates and uploads the exact signed IPA and approved
  listing assets; review submission and automatic release remain explicit.
* Signing keys, store credentials, evidence archives and approval records are
  never committed or printed.
* Existing `ci`, `api-integration`, `mobile-ci`, `mobile-native-ci`,
  `release-candidate` and `store-release` policy workflows pass on the same
  Phase 9 commit.

Phase 9 implementation acceptance means `store_delivery_controls_ready`, not
`submitted` or `released`. Those states require successful protected delivery
and external store review.

## Phase 10 adaptive-lighting acceptance criteria

Phase 10 is accepted only when:

* the production camera measures real native preview frames rather than a
  manual brightness simulation;
* centre-weighted luminance, shadow loss and highlight clipping distinguish
  balanced light, low light, strong backlight and harsh direct light;
* adaptive exposure is smoothed and recommended only between -0.7 and +0.8 EV;
  all exposure controls are limited to the native camera range and the product
  safety range of -1.0 to +1.5 EV;
* naturally deep centre luminance does not trigger brightening by itself;
  low-light compensation requires whole-scene shadow loss;
* tap-to-focus also sets the native exposure point;
* a manual exposure override is available without applying post-capture pixel
  transformations;
* guidance states that darkness and clipped sunlight cannot be reconstructed
  when the sensor did not record detail;
* no path infers race or ethnicity, applies whitening, smoothing or a beauty
  filter, or claims exact biological melanin measurement;
* unit tests cover balanced, low-light, backlit and clipped-highlight cases;
* `ci`, `api-integration`, `mobile-ci`, `mobile-native-ci`,
  `release-candidate` and `store-release` pass on the same commit; and
* physical iPhone installation is not claimed without a signed build installed
  from macOS/Xcode onto a provisioned device.

## Phase 11 person-aware-metering acceptance criteria

Phase 11 is accepted only when:

* face detection and pose-landmark fallback run on-device on Android and iOS;
* the app localizes a person but does not recognize identity or infer race,
  ethnicity, age, health, emotion, or biological melanin;
* frame data, face boxes, pose landmarks and person regions are not persisted,
  logged, uploaded, or used for training;
* low-confidence pose noise is rejected rather than treating dark object edges
  as a person;
* person-region luminance, shadow fraction, highlight fraction and contrast are
  evaluated separately from the whole scene;
* naturally deep person luminance never causes brightening without independent
  evidence that visible detail is being lost;
* detected-person focus and exposure points remain bounded and a user tap can
  deliberately override automatic selection;
* the saved image receives no whitening, lightening, smoothing, recolouring,
  reshaping or generative replacement;
* tests cover a detailed dark person beside a black object, lost person-region
  detail, bright-screen backlight, low-confidence pose noise and rotation;
* native Android and unsigned iOS builds pass on the same commit; and
* physical-device results are not claimed until the deep-skin/dark-object test
  matrix is completed on representative Android and iPhone hardware.

## Phase 12 aspect and dynamic-range acceptance criteria

Phase 12 is accepted only when:

* the native camera visibly offers 4:3 and 9:16 composition;
* tap-to-meter and person-region overlays remain aligned after preview crop;
* the selected ratio is applied to the encoded image with a geometric crop
  only, and source/output dimensions plus crop status are recorded;
* the framed output remains at least 4K equivalent or fails closed without
  upscaling;
* no framing path adjusts skin tone, brightness, colour, saturation, contrast,
  texture, facial structure, or identity;
* person and scene 10th, 50th, 90th and 98th luminance percentiles inform
  direct-sun, mixed sun/shadow, backlight, open-shade and dark-room decisions;
* direct sun protects person-region highlights with bounded negative EV;
* detailed open shade does not cause deep skin to be lifted toward middle grey;
* dark-room compensation requires lost person-region shadow and contrast
  evidence rather than darkness alone;
* tests cover exact aspect output, retained pixel colour and every new lighting
  environment;
* Flutter analysis, mobile tests, native configuration, Android/iOS release
  builds and the Android device smoke test pass; and
* real-device sunlight/shade quality is not claimed until the physical-device
  matrix records the exact build and representative scenes.
