import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:melanintruth_mobile/src/capture_framing.dart';

Uint8List _portraitPng() {
  final image = img.Image(width: 300, height: 400);
  img.fill(image, color: img.ColorRgb8(44, 31, 23));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  test('4:3 preserves an already matching portrait frame', () async {
    final result = await frameCapture(
      bytes: _portraitPng(),
      contentType: 'image/png',
      aspect: CaptureAspect.fourThree,
    );

    expect(result.width, 300);
    expect(result.height, 400);
    expect(result.cropApplied, isFalse);
  });

  test('9:16 creates an exact centred portrait crop', () async {
    final result = await frameCapture(
      bytes: _portraitPng(),
      contentType: 'image/png',
      aspect: CaptureAspect.nineSixteen,
    );

    expect(result.width, 225);
    expect(result.height, 400);
    expect(result.width / result.height, closeTo(9 / 16, 0.001));
    expect(result.cropApplied, isTrue);
    expect(result.sourceWidth, 300);
    expect(result.sourceHeight, 400);
  });

  test(
    'geometric PNG crop does not change the retained pixel colour',
    () async {
      final result = await frameCapture(
        bytes: _portraitPng(),
        contentType: 'image/png',
        aspect: CaptureAspect.nineSixteen,
      );
      final decoded = img.decodePng(result.bytes)!;
      final pixel = decoded.getPixel(decoded.width ~/ 2, decoded.height ~/ 2);

      expect(pixel.r.toInt(), 44);
      expect(pixel.g.toInt(), 31);
      expect(pixel.b.toInt(), 23);
    },
  );

  test('9:16 preview maps taps back to the cropped 4:3 sensor frame', () {
    final geometry = PreviewCoverGeometry.calculate(
      viewportWidth: 360,
      viewportHeight: 640,
      sourceWidth: 300,
      sourceHeight: 400,
    );

    expect(geometry.sensorX(180), closeTo(0.5, 0.001));
    expect(geometry.sensorY(320), closeTo(0.5, 0.001));
    expect(geometry.sensorX(0), greaterThan(0));
    expect(geometry.sensorX(360), lessThan(1));
    expect(geometry.viewportX(0.5), closeTo(180, 0.001));
  });
}
