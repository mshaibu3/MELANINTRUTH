# Phase 10 — adaptive melanin-safe camera metering

Phase 10 improves native sensor acquisition in dim rooms, strong backlight and
direct sun. It does not infer race, classify ethnicity, brighten pixels after
capture, or apply a skin filter.

## Camera behaviour

The native camera streams a small, sampled luminance grid while the preview is
open. The analysis prioritises the centre guide, where the person is expected
to be positioned, and measures:

* centre and whole-frame luminance;
* lost shadow detail;
* clipped highlight detail; and
* centre-to-background contrast.

The app classifies the capture environment as measuring, balanced, low light,
strong backlight or harsh light. It shows direct guidance and applies a
smoothed, bounded sensor exposure offset when adaptive exposure is enabled.
Adaptive recommendations stay between -0.7 and +0.8 EV; all controls are also
constrained to the phone range and the product safety range of -1.0 to +1.5 EV. The person can disable adaptive
metering and use the camera's supported manual compensation range.

Tap-to-focus also sets the native exposure point. Flash remains disabled
because an uncontrolled flash can materially change visible skin appearance.
The saved and uploaded image remains the camera's original JPEG/PNG; no
whitening, lightening, smoothing, recolouring or identity alteration occurs.

## Scientific limitation

Software cannot recover colour or texture that the sensor never recorded. A
dark room still needs photons, and direct sun can clip detail before capture.
The app therefore asks the person to add soft neutral light, turn away from a
bright window, use open shade, or move direct sun to the side when bounded
sensor exposure cannot produce a reliable capture.

The metering algorithm uses image luminance only. It does not identify Black
people, infer race, infer ethnicity, or claim an exact biological melanin
measurement.

Absolute centre brightness is never used by itself to brighten the person.
Low-light compensation requires whole-scene shadow loss, and backlight uses the
relative centre-to-background difference. This prevents naturally deep skin
from being pushed toward middle grey merely because its luminance is lower.

## Verification

Pure tests cover balanced light, dim light, backlight, clipped sunlight and
the conservative exposure bounds. Native CI must build Android and iOS,
validate the native configuration, and run the consent/accessibility Android
emulator journey before Phase 10 is accepted.

Installing on a physical iPhone additionally requires macOS, Xcode, an Apple
Developer signing identity, a provisioning profile containing the device, and
the device to trust the developer identity. Windows cannot create or install a
valid iOS application bundle.
