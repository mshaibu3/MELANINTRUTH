# Phase 8 Professional Native Camera

Phase 8 provides a mobile-only professional capture interface. It uses the
phone's native camera hardware through Flutter's `camera` plugin and does not
introduce a web capture path.

## Capture sequence

1. Required image-processing and cloud-processing consent is active.
2. The mobile app initialises the available native cameras.
3. The rear camera is selected by default with audio disabled and
   `ResolutionPreset.max`.
4. Flash is disabled because flash would materially change visible skin
   appearance; capture fails safely if the controller cannot guarantee this.
5. A live native preview is displayed inside the Flutter application with
   tap-to-focus and exposure metering where the selected camera supports them.
6. The user may deliberately switch between available rear and front cameras.
7. The app captures the original encoded JPEG or PNG.
8. The app reads the pixel dimensions from the encoded image and rejects a
   capture below 3840×2160 in both supported orientations.
9. The app rejects empty, corrupt, unsupported, cancelled, unavailable, or
   larger-than-25-MB captures.
10. A SHA-256 checksum is calculated locally.
11. Width, height, camera name, lens direction, resolution preset, capture
    timestamp, and verified 4K status accompany the governed upload lifecycle.
12. The API validates professional capture metadata before issuing or completing
    the upload.
13. Existing capture-quality, consent, analysis, privacy, and no-beautification
    controls continue unchanged.
14. After capture, the user may explicitly select **Save original to device**.
    This stores the full-resolution image in a `MelaninTruth` device album at
    maximum quality. Saving is never automatic and does not apply a filter,
    colour adjustment, smoothing, resizing, or identity change.

## Image-integrity rules

* The app never upscales a lower-resolution picture to satisfy the 4K gate.
* It never applies whitening, lightening, smoothing, reshaping, blemish removal,
  or an identity-changing filter.
* It does not claim to measure exact biological melanin.
* Camera metadata cannot override dimensions parsed from the captured bytes.
* Raw image bytes and signed storage locations are never written to logs.

## Device boundary

`ResolutionPreset.max` requests the highest still resolution exposed by the
device and native camera driver. Hardware capabilities differ. A phone that
cannot produce an encoded still image of at least 3840×2160 fails closed with
retake/device guidance; the application does not manufacture missing pixels.

Physical-device evidence is required for every supported handset family,
including rear/front switching, permission denial, cancellation, portrait and
landscape capture, low storage, interrupted upload, consent withdrawal, and
accessibility.
