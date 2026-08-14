# Phase 11 — person-aware metering near dark objects

Phase 11 addresses scenes where a person with naturally deep skin is close to
dark furniture while a television, window, lamp, or sunlit background dominates
the camera's automatic exposure.

## Implemented pipeline

1. Native preview frames remain on the Android or iOS device.
2. ML Kit face detection locates visible faces without recognizing identity.
3. When no face box is available, the bundled base pose model uses confident
   head or upper-body landmarks as a fallback.
4. Low-confidence pose points are rejected so straight furniture edges are not
   accepted as evidence of a person.
5. The selected human region is transformed back into sensor coordinates and
   sampled separately from the scene and nearby objects.
6. Exposure decisions use person-region luminance, shadow loss, highlight
   clipping, and local contrast. A low luminance value alone never triggers
   brightening.
7. The native focus/exposure point follows the person region. Adjustment remains
   bounded and smoothed within the device and product EV limits.
8. A deliberate tap overrides automatic selection for multi-person or difficult
   scenes.

## Privacy and governance boundary

The detector performs localization, not identity recognition. It does not infer
race, ethnicity, age, health, emotion, or biological melanin. Preview frames,
face boxes, pose landmarks, and metering regions are not stored, logged,
uploaded, or used for model training. The supplied child reference photograph
is a local failure-case reference only and is not committed to the repository.

The saved photograph remains the original native capture. Person-aware metering
changes only camera exposure and focus before capture; it does not whiten,
lighten, smooth, recolour, reshape, regenerate, or replace pixels.

## Scientific limitations

Person detection can fail when a subject is very small, heavily occluded,
blurred, turned away, or recorded with too few photons. Pose detection can track
only one primary person at a time. No algorithm can reconstruct truthful colour
or texture that the camera sensor never captured. The app therefore shows a
manual tap fallback and asks for soft neutral light, a closer position, or a
change of angle when confidence or recoverable detail is insufficient.

The production dependency requires iOS 15.5 or later. Android remains above ML
Kit's minimum API requirement through the existing application minimum SDK.

## Verification

Synthetic tests prove that:

* a detailed dark person region remains acceptable beside a black object;
* exposure increases only when shadow and contrast evidence show lost detail;
* a bright display behind a located person is classified as backlight;
* low-confidence pose noise is rejected;
* face and pose coordinates remain bounded across camera rotation; and
* all exposure recommendations stay within the existing conservative limits.

Physical-device validation must include deep skin beside dark matte and glossy
objects, a bright television, a window, direct sun, open shade, low warm light,
and soft neutral light. Results must be reviewed for detail preservation without
forcing naturally deep skin toward middle grey.
