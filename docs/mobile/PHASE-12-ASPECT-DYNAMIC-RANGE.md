# Phase 12 — professional aspect framing and dynamic-range metering

Phase 12 adds deliberate 4:3 and 9:16 composition to the native mobile camera
and strengthens acquisition for direct sunlight, bright backgrounds, open
shade, mixed sun/shadow and dark rooms.

## Capture framing

* The camera always requests the device's maximum supported still resolution.
* The live preview uses the selected 4:3 or 9:16 crop, and tap-to-meter
  coordinates are mapped back to the uncropped sensor preview.
* After capture, orientation is normalised and only a centred geometric crop is
  applied. There is no exposure, colour, saturation, contrast, skin-tone,
  texture, facial, or generative transformation.
* Crop metadata records the selected ratio, source dimensions, output
  dimensions and whether a crop was applied.
* The framed result must still satisfy the professional 4K threshold. The app
  never upscales or invents pixels when a source camera lacks enough detail.

## Dynamic-range-aware acquisition

The frame-local lighting engine measures scene and detected-person 10th, 50th,
90th and 98th luminance percentiles in addition to shadow, highlight and
contrast evidence. It uses this evidence to distinguish:

* direct sun that is clipping person-region highlights;
* mixed sunlight and deep shadow across the person;
* strong background light from the sun, a window, or a screen;
* detailed open shade that must not be lifted toward middle grey; and
* a genuinely dark room where person-region detail is being lost.

Highlight-threatening conditions receive a faster bounded negative sensor EV
response. Backlight compensation is deliberately capped to avoid sacrificing
all highlight detail. Low-light compensation still requires independent
evidence of lost contrast and shadow detail; naturally deep skin luminance by
itself never triggers brightening.

## Scientific and safety boundary

This is single-exposure, person-aware sensor metering, not unrestricted HDR
generation. It cannot reconstruct clipped highlights, crushed shadows, colour,
or texture that the camera sensor did not record. The app should instruct the
user to turn away from direct sun, move into open shade, or add soft neutral
light when the scene exceeds the sensor's dynamic range.

No frame, face box, pose landmark, or lighting sample is persisted, logged,
uploaded, or used for training. The system does not recognise identity or infer
race, ethnicity, age, health, emotion, or biological melanin.

## Verification

Automated tests cover exact 4:3 and 9:16 framing, retained PNG pixel colour,
direct-sun highlight protection, mixed sun/shadow, detailed open shade,
dark-room loss and the existing person-versus-dark-object cases. Final release
evidence still requires physical-device captures on representative Android and
iPhone hardware in neutral light, open shade, direct sun, window backlight and
low neutral light.
