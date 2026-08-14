# MelaninTruth Mobile

Consent-first Flutter application for governed visible skin-appearance analysis. The application does not claim exact biological melanin measurement and does not provide whitening, lightening, smoothing, reshaping, or identity-changing effects.

## Development

```bash
flutter pub get
flutter run
```

A development build without `MELANINTRUTH_API_BASE_URL` uses the local preview gateway. Release builds fail closed instead of entering preview mode.

## Configured builds

```bash
flutter run \
  --dart-define=MELANINTRUTH_API_BASE_URL=https://api.example.com
```

Production endpoints must use HTTPS.

## Verification

```bash
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
python tool/verify_native_config.py
```

## Professional camera capture

Production builds use the native `camera` plugin rather than the browser
preview or a simulated image. The capture screen opens a live camera preview,
defaults to the rear lens for the highest-quality sensor, and lets the user
switch between rear and front cameras. It requests the highest supported
`ResolutionPreset.max` mode, disables audio, captures JPEG/PNG bytes, reads the
encoded pixel dimensions, and fails closed unless the image is at least
3840×2160. The client records only safe capture
metadata (dimensions, camera name, lens direction, preset, timestamp) and a
SHA-256 checksum; it never logs the image bytes.

4K is device-dependent. A phone that cannot produce a genuine 3840×2160 image
is rejected with a clear retake/device capability message rather than silently
downgrading to 1080p. The analysis remains an estimate of visible appearance
under standardised lighting, not an exact biological melanin measurement.

After a successful capture, **Save original to device** writes the
full-resolution JPEG/PNG at maximum quality into the `MelaninTruth` album in
Android Pictures or iOS Photos. Saving is an explicit, optional action: the app
never silently stores a sensitive face image in the public gallery. The saved
copy receives no whitening, lightening, smoothing, reshaping, colour filter, or
other appearance change. Android 10 and later use scoped media storage; Android
9 and earlier request legacy write permission only when saving. iOS requests
add-only Photos permission when saving.

## Adaptive low-light and backlight metering

The production camera measures luminance from live native frames and prioritises
the person inside the centre guide. It identifies low light, strong backlight
and clipped direct light without inferring race or ethnicity. Bounded,
smoothed exposure compensation is applied at the phone sensor when adaptive
exposure is enabled; the user can disable it and use the camera's supported
manual EV range. Tap-to-focus also sets the exposure point.

This is capture-time metering, not a filter. The app does not brighten,
recolour, smooth or regenerate the resulting image. A room with insufficient
light still requires soft neutral illumination, and clipped direct sun still
requires repositioning because detail the sensor never records cannot be
recovered responsibly.

## Person-aware metering near dark objects

The native camera now runs bundled ML Kit face detection with pose-landmark
fallback. A confident face, head or upper-body region is sampled separately
from dark furniture, clothing and the room. Native focus and exposure follow
that human region, while shadow loss and local contrast—not darkness alone—
decide whether compensation is needed. Tapping a person overrides automatic
selection in multi-person or difficult scenes.

This is person localization, not recognition. It does not infer identity,
race, ethnicity, age or biological melanin, and it never stores or uploads
preview frames, face boxes, pose landmarks or metering regions. If the sensor
records no recoverable detail, the app asks for softer light or repositioning
instead of hallucinating colour. See
`docs/mobile/PHASE-11-PERSON-AWARE-METERING.md` for the full boundary.

## Professional framing and difficult light

The native camera offers 4:3 and 9:16 composition. It captures at maximum
native resolution, maps focus/person metering through the cropped preview, and
applies only the matching geometric crop to the encoded still. The output is
never upscaled and receives no colour, skin-tone, texture, facial or generative
edit.

Dynamic-range-aware person metering evaluates luminance percentiles separately
for the scene and detected person. It protects highlights in direct sun,
identifies mixed sun/shadow and strong backlight, preserves detailed open shade
without lifting deep skin toward middle grey, and increases exposure in a dark
room only when contrast and shadow evidence show that sensor detail is being
lost. See `docs/mobile/PHASE-12-ASPECT-DYNAMIC-RANGE.md`.

The `mobile-native-ci` workflow also builds unsigned Android and iOS release artifacts and runs the consent/accessibility smoke test on an Android emulator. Native jobs have explicit time limits, and newer runs cancel older runs for the same branch so an emulator fault cannot occupy a runner indefinitely.

## Android signing

Copy `android/key.properties.example` to `android/key.properties` and provide the protected release-keystore values locally or through the release environment. Never commit the real properties file, keystore, passwords, or aliases.

The committed Gradle configuration does not fall back to debug signing for release builds.

## Release boundary

The committed native projects support reproducible unsigned release builds. Store submission still requires protected signing credentials, store entitlements, final production endpoint configuration, privacy declarations, approved branding assets, physical-device camera and permission testing, accessibility review, and release governance approval.
