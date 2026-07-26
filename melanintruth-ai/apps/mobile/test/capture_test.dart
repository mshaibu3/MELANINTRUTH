import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melanintruth_mobile/src/capture.dart';

Uint8List _pngHeader(int width, int height) {
  final bytes = Uint8List(24);
  bytes.setAll(0, const <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  bytes.setAll(12, const <int>[0x49, 0x48, 0x44, 0x52]);
  void write32(int offset, int value) {
    bytes[offset] = (value >> 24) & 0xff;
    bytes[offset + 1] = (value >> 16) & 0xff;
    bytes[offset + 2] = (value >> 8) & 0xff;
    bytes[offset + 3] = value & 0xff;
  }

  write32(16, width);
  write32(20, height);
  return bytes;
}

Uint8List _jpegSof(int width, int height) {
  final bytes = Uint8List(21);
  bytes.setAll(0, const <int>[0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08]);
  bytes[7] = (height >> 8) & 0xff;
  bytes[8] = height & 0xff;
  bytes[9] = (width >> 8) & 0xff;
  bytes[10] = width & 0xff;
  return bytes;
}

void main() {
  test(
    'professional source defaults to the rear lens for calibrated capture',
    () {
      final source = ProfessionalCameraCaptureSource(
        cameraLoader: () async => const <CameraDescription>[],
      );
      expect(source.activeLens, CameraLensDirection.back);
    },
  );

  test('parses PNG dimensions and identifies 4K metadata', () {
    final dimensions = parseImageDimensions(_pngHeader(3840, 2160));
    expect(dimensions?.width, 3840);
    expect(dimensions?.height, 2160);

    final metadata = CaptureMetadata(
      width: dimensions!.width,
      height: dimensions.height,
      cameraName: 'test-camera',
      lensDirection: 'front',
      resolutionPreset: 'max',
      capturedAt: DateTime.utc(2026, 1, 1),
    );
    expect(metadata.isAtLeast4K, isTrue);
    expect(metadata.toJson()['is_at_least_4k'], isTrue);
  });

  test('rejects a capture below the professional resolution threshold', () {
    expect(
      () => validateCaptureResolution(width: 1920, height: 1080),
      throwsA(isA<CaptureException>()),
    );
  });

  test('parses JPEG SOF dimensions', () {
    final dimensions = parseImageDimensions(_jpegSof(3840, 2160));
    expect(dimensions?.width, 3840);
    expect(dimensions?.height, 2160);
  });

  test('accepts portrait 4K dimensions', () {
    expect(
      () => validateCaptureResolution(width: 2160, height: 3840),
      returnsNormally,
    );
  });
}
