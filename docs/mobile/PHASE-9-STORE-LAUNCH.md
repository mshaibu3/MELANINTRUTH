# Phase 9 Store Launch

Phase 9 converts the verified professional native application into a guarded Apple App Store and Google Play delivery process. It never treats the existence of a workflow as evidence that the app has been published.

## Delivered controls

* Production app identity remains `com.hakilixlabs.melanintruth`.
* Android and iOS use a full-bleed, opaque MelaninTruth camera-and-tone brand mark.
* Google Play receives a 512×512 icon, 1024×500 feature graphic, English (UK) listing copy and release notes.
* App Store Connect receives English (UK) listing copy, approved real-UI screenshots and the signed IPA.
* Google Play delivery uses the Android Publisher API edit, bundle, listing, image and track resources.
* App Store delivery validates and uploads the signed IPA with Apple's command-line service, then uses pinned Fastlane automation for metadata, screenshots and optional review submission.
* Store delivery runs only through the protected `mobile-store-production` GitHub environment.
* Every production action is tied to an exact commit, version, API endpoint, device-evidence digest and four independent approvals.
* Release artifacts and store jobs are time bounded, use read-only repository permissions by default and remove temporary signing material.

## Required protected configuration

The `mobile-store-production` environment must require an authorised reviewer and contain the following secrets.

The application records must first exist in App Store Connect and Google Play
Console under `com.hakilixlabs.melanintruth`. Apple does not permit creation of
the initial app record through the App Store Connect API. The Google Play
service account must be linked to the existing Play Console application before
the Android Publisher API can create an edit.

### Shared evidence

* `STORE_RELEASE_APPROVAL_JSON_BASE64`
* `PHYSICAL_DEVICE_EVIDENCE_JSON_BASE64`
* `STORE_SCREENSHOTS_ZIP_BASE64`

The screenshot archive must contain `android/` and `ios/` directories with at least two screenshots per platform. Screenshots must come from the real native app and must contain no raw user image, token, signed URL or personal data.

### Google Play

* `ANDROID_KEYSTORE_BASE64`
* `ANDROID_KEYSTORE_PASSWORD`
* `ANDROID_KEY_ALIAS`
* `ANDROID_KEY_PASSWORD`
* `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON_BASE64`

The service account must be restricted to the MelaninTruth application and only the release functions required for the selected track.

### App Store Connect

* `IOS_CERTIFICATE_P12_BASE64`
* `IOS_CERTIFICATE_PASSWORD`
* `IOS_PROVISIONING_PROFILE_BASE64`
* `IOS_KEYCHAIN_PASSWORD`
* `APPLE_TEAM_ID`
* `APP_STORE_CONNECT_KEY_ID`
* `APP_STORE_CONNECT_ISSUER_ID`
* `APP_STORE_CONNECT_PRIVATE_KEY_BASE64`

The API key must use the least-privilege App Manager role required for build delivery and submission.

## Evidence and approval

Start from:

* `docs/mobile/store/phase9-physical-device-evidence.template.json`
* `docs/mobile/store/phase9-release-approval.template.json`

Every physical-device scenario must pass for the exact release commit. The approval record must bind the SHA-256 digest of that evidence and contain named, timestamped scientific-governance, security, privacy and release-manager approvals.

The policy rejects placeholder URLs, mismatched versions or commits, missing screenshots, incomplete scenarios, altered evidence, absent approvers and non-HTTPS production endpoints.

## Store actions

The `store-release` workflow defaults to non-public delivery:

* Google Play defaults to the `internal` track with `draft` status.
* App Store Connect defaults to build and metadata upload without automatic release.

Moving Google Play to `production` with `completed`, submitting iOS for review, or selecting automatic iOS release requires an explicit workflow dispatch and protected-environment approval.

## Scientific and privacy boundary

Store copy must preserve this limitation:

> This is an estimated visible skin appearance under standardised lighting assumptions, not an exact biological melanin measurement.

The application does not beautify, whiten, lighten, smooth, reshape or alter identity. It does not diagnose disease. Store screenshots may never use generated UI mockups or unconsented user images.

## Release status

Phase 9 code acceptance means `store_delivery_controls_ready`. The status becomes `submitted` only after the protected workflow successfully delivers the exact approved build. It becomes `released` only after the relevant store approves and makes that version available. Repository tests cannot replace production credentials, physical-device evidence, store review or store approval.
