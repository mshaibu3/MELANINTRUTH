import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:melanintruth_mobile/src/capture.dart';
import 'package:melanintruth_mobile/src/gallery.dart';

void main() {
  test('creates a controlled JPEG gallery filename from capture metadata', () {
    final image = CapturedImage(
      bytes: Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xd9]),
      contentType: 'image/jpeg',
      fileName: '../../unsafe camera name.jpg',
      metadata: CaptureMetadata(
        width: 3840,
        height: 2160,
        cameraName: 'rear',
        lensDirection: 'back',
        resolutionPreset: 'max',
        capturedAt: DateTime.utc(2026, 8, 14, 12, 34, 56, 789),
      ),
    );

    expect(
      captureGalleryFileName(image),
      'MelaninTruth_20260814T123456_789Z.jpg',
    );
  });

  test('preserves PNG format in the controlled gallery filename', () {
    final image = CapturedImage(
      bytes: Uint8List.fromList(const [0x89, 0x50, 0x4e, 0x47]),
      contentType: 'image/png',
      fileName: 'capture.png',
      metadata: CaptureMetadata(
        width: 3840,
        height: 2160,
        cameraName: 'rear',
        lensDirection: 'back',
        resolutionPreset: 'max',
        capturedAt: DateTime.utc(2026, 8, 14),
      ),
    );

    expect(captureGalleryFileName(image), endsWith('.png'));
  });
}
