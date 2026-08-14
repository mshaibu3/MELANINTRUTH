import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Composition ratios exposed by the professional camera.
///
/// The label follows camera convention. In portrait orientation 4:3 is
/// rendered as 3:4 and 9:16 as 9:16; in landscape the values are reversed.
enum CaptureAspect {
  fourThree('4:3', 4, 3),
  nineSixteen('9:16', 16, 9);

  const CaptureAspect(this.label, this.longSide, this.shortSide);

  final String label;
  final int longSide;
  final int shortSide;

  double ratioForOrientation({required bool portrait}) =>
      portrait ? shortSide / longSide : longSide / shortSide;

  String get metadataValue => switch (this) {
    CaptureAspect.fourThree => '4:3',
    CaptureAspect.nineSixteen => '9:16',
  };
}

class FramedCapture {
  const FramedCapture({
    required this.bytes,
    required this.width,
    required this.height,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.cropApplied,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int sourceWidth;
  final int sourceHeight;
  final bool cropApplied;
}

/// Maps between the uncropped camera preview and the visible aspect viewport.
/// Keeping this geometry explicit prevents tap-to-meter and the person overlay
/// from drifting when 9:16 crops the sides of a 4:3 sensor preview.
class PreviewCoverGeometry {
  const PreviewCoverGeometry({
    required this.renderedWidth,
    required this.renderedHeight,
    required this.offsetX,
    required this.offsetY,
  });

  factory PreviewCoverGeometry.calculate({
    required double viewportWidth,
    required double viewportHeight,
    required double sourceWidth,
    required double sourceHeight,
  }) {
    final scale = math.max(
      viewportWidth / sourceWidth,
      viewportHeight / sourceHeight,
    );
    final renderedWidth = sourceWidth * scale;
    final renderedHeight = sourceHeight * scale;
    return PreviewCoverGeometry(
      renderedWidth: renderedWidth,
      renderedHeight: renderedHeight,
      offsetX: (viewportWidth - renderedWidth) / 2,
      offsetY: (viewportHeight - renderedHeight) / 2,
    );
  }

  final double renderedWidth;
  final double renderedHeight;
  final double offsetX;
  final double offsetY;

  double sensorX(double viewportX) =>
      ((viewportX - offsetX) / renderedWidth).clamp(0.0, 1.0).toDouble();
  double sensorY(double viewportY) =>
      ((viewportY - offsetY) / renderedHeight).clamp(0.0, 1.0).toDouble();
  double viewportX(double normalizedX) => offsetX + normalizedX * renderedWidth;
  double viewportY(double normalizedY) =>
      offsetY + normalizedY * renderedHeight;
}

/// Applies only an orientation bake and a centred geometric crop.
///
/// No brightness, colour, contrast, smoothing, reshaping, or generative
/// operation is permitted here. Running in an isolate keeps 4K decoding and
/// encoding off the camera UI thread.
Future<FramedCapture> frameCapture({
  required Uint8List bytes,
  required String contentType,
  required CaptureAspect aspect,
}) => Isolate.run(
  () =>
      _frameCaptureSync(bytes: bytes, contentType: contentType, aspect: aspect),
);

FramedCapture _frameCaptureSync({
  required Uint8List bytes,
  required String contentType,
  required CaptureAspect aspect,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException(
      'The camera image could not be decoded for the selected aspect ratio.',
    );
  }

  final oriented = img.bakeOrientation(decoded);
  final sourceWidth = oriented.width;
  final sourceHeight = oriented.height;
  final portrait = sourceHeight > sourceWidth;
  final targetRatio = aspect.ratioForOrientation(portrait: portrait);
  final sourceRatio = sourceWidth / sourceHeight;

  var cropWidth = sourceWidth;
  var cropHeight = sourceHeight;
  if ((sourceRatio - targetRatio).abs() > 0.002) {
    if (sourceRatio > targetRatio) {
      cropWidth = (sourceHeight * targetRatio).floor();
    } else {
      cropHeight = (sourceWidth / targetRatio).floor();
    }
  }

  final cropApplied = cropWidth != sourceWidth || cropHeight != sourceHeight;
  final framed = cropApplied
      ? img.copyCrop(
          oriented,
          x: ((sourceWidth - cropWidth) / 2).floor(),
          y: ((sourceHeight - cropHeight) / 2).floor(),
          width: cropWidth,
          height: cropHeight,
        )
      : oriented;

  final encoded = switch (contentType) {
    'image/png' => img.encodePng(framed, level: 6),
    'image/jpeg' => img.encodeJpg(framed, quality: 100),
    _ => throw const FormatException(
      'Only JPEG and PNG camera captures are supported.',
    ),
  };

  return FramedCapture(
    bytes: Uint8List.fromList(encoded),
    width: framed.width,
    height: framed.height,
    sourceWidth: sourceWidth,
    sourceHeight: sourceHeight,
    cropApplied: cropApplied,
  );
}
