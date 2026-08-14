import 'package:camera/camera.dart';

enum CameraLightingCondition {
  measuring,
  balanced,
  lowLight,
  backlit,
  harshLight,
}

enum PersonRegionSource { face, poseHead, poseBody, manual }

/// A non-biometric, frame-local region used only for exposure metering.
/// Coordinates are normalized to the sensor frame and are never persisted.
class PersonMeteringRegion {
  const PersonMeteringRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.confidence,
    required this.source,
    this.previewLeft,
    this.previewTop,
    this.previewRight,
    this.previewBottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;
  final double confidence;
  final PersonRegionSource source;
  final double? previewLeft;
  final double? previewTop;
  final double? previewRight;
  final double? previewBottom;

  double get width => right - left;
  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
  double get previewCenterX =>
      ((previewLeft ?? left) + (previewRight ?? right)) / 2;
  double get previewCenterY =>
      ((previewTop ?? top) + (previewBottom ?? bottom)) / 2;

  String get label => switch (source) {
    PersonRegionSource.face => 'Face located',
    PersonRegionSource.poseHead => 'Head located',
    PersonRegionSource.poseBody => 'Person located',
    PersonRegionSource.manual => 'Manual person region',
  };

  bool contains(double x, double y) =>
      x >= left && x <= right && y >= top && y <= bottom;
}

class LightingSample {
  const LightingSample({
    required this.averageLuma,
    required this.centerLuma,
    required this.shadowFraction,
    required this.highlightFraction,
    required this.contrast,
    this.personRegion,
    this.personLuma,
    this.personShadowFraction,
    this.personHighlightFraction,
    this.personContrast,
  });

  final double averageLuma;
  final double centerLuma;
  final double shadowFraction;
  final double highlightFraction;
  final double contrast;
  final PersonMeteringRegion? personRegion;
  final double? personLuma;
  final double? personShadowFraction;
  final double? personHighlightFraction;
  final double? personContrast;

  bool get personDetected => personRegion != null && personLuma != null;
}

class CameraLightingAssessment {
  const CameraLightingAssessment({
    required this.condition,
    required this.sample,
    required this.suggestedExposureEv,
    required this.guidance,
  });

  static const measuring = CameraLightingAssessment(
    condition: CameraLightingCondition.measuring,
    sample: LightingSample(
      averageLuma: 0,
      centerLuma: 0,
      shadowFraction: 0,
      highlightFraction: 0,
      contrast: 0,
    ),
    suggestedExposureEv: 0,
    guidance: 'Measuring light around the person…',
  );

  final CameraLightingCondition condition;
  final LightingSample sample;
  final double suggestedExposureEv;
  final String guidance;

  bool get captureReady => condition == CameraLightingCondition.balanced;

  String get label => switch (condition) {
    CameraLightingCondition.measuring => 'Measuring light',
    CameraLightingCondition.balanced => 'Lighting balanced',
    CameraLightingCondition.lowLight => 'Low light',
    CameraLightingCondition.backlit => 'Strong backlight',
    CameraLightingCondition.harshLight => 'Highlights at risk',
  };
}

/// Evaluates exposure from measured light only. It never classifies skin,
/// estimates race, or transforms pixels. Centre weighting gives the person in
/// the guide priority when the room or background is much brighter.
CameraLightingAssessment assessLightingSample(LightingSample sample) {
  final center = sample.centerLuma;
  final average = sample.averageLuma;
  final shadow = sample.shadowFraction;
  final highlight = sample.highlightFraction;
  final personDetected = sample.personDetected;
  final subject = sample.personLuma ?? center;
  final subjectShadow = sample.personShadowFraction ?? shadow;
  final subjectHighlight = sample.personHighlightFraction ?? highlight;
  final subjectContrast = sample.personContrast ?? sample.contrast;

  // When on-device AI locates a person, the decision is based on detail in
  // that region rather than similarly dark furniture. Darkness by itself is
  // never treated as a failure: lost texture/contrast must also be present.
  if (personDetected &&
      ((subjectShadow > 0.62 && subjectContrast < 0.16) ||
          (subject < 0.10 && subjectContrast < 0.12))) {
    final ev = ((0.24 - subject) * 2.8 + (0.16 - subjectContrast) * 1.8)
        .clamp(0.25, 0.8)
        .toDouble();
    return CameraLightingAssessment(
      condition: CameraLightingCondition.lowLight,
      sample: sample,
      suggestedExposureEv: ev,
      guidance:
          'A person is located separately from nearby dark objects, but the sensor is losing detail in that person region. Add soft neutral light or move closer without using flash.',
    );
  }

  if (personDetected &&
      ((average - subject > 0.17 && highlight > 0.09) ||
          (subject < 0.32 && highlight > 0.20))) {
    final ev = ((average - subject) * 1.35 + highlight * 0.35)
        .clamp(0.25, 0.7)
        .toDouble();
    return CameraLightingAssessment(
      condition: CameraLightingCondition.backlit,
      sample: sample,
      suggestedExposureEv: ev,
      guidance:
          'The person is located, but a bright screen, window, or sun is dominating the scene. Turn away from it or place the light to the side.',
    );
  }

  if (personDetected &&
      (subjectHighlight > 0.20 || (subject > 0.80 && subjectContrast < 0.14))) {
    final ev = -((subject - 0.68) * 1.4 + subjectHighlight).clamp(0.25, 0.7);
    return CameraLightingAssessment(
      condition: CameraLightingCondition.harshLight,
      sample: sample,
      suggestedExposureEv: ev.toDouble(),
      guidance:
          'Direct light is clipping detail on the detected person. Move into open shade or turn so the light reaches the face from the side.',
    );
  }

  if (personDetected) {
    return CameraLightingAssessment(
      condition: CameraLightingCondition.balanced,
      sample: sample,
      suggestedExposureEv: 0,
      guidance:
          'A person is separated from nearby objects and visible detail is preserved. Natural pigmentation and texture will not be changed.',
    );
  }

  // Do not brighten from centre luminance alone: naturally deep skin can be
  // correctly exposed at a lower luma. Low light requires whole-scene shadow
  // loss as evidence, which avoids pushing deep skin toward middle grey.
  if ((average < 0.20 && shadow > 0.65) || average < 0.10) {
    final ev = ((0.28 - average) * 4.0).clamp(0.25, 0.8).toDouble();
    return CameraLightingAssessment(
      condition: CameraLightingCondition.lowLight,
      sample: sample,
      suggestedExposureEv: ev,
      guidance:
          'The sensor is losing shadow detail. Adaptive exposure is helping, but add soft neutral light or move toward a window without facing direct sun.',
    );
  }

  if ((average - center > 0.16 && highlight > 0.10) ||
      (center < 0.34 && highlight > 0.20)) {
    final gap = average - center;
    final ev = (gap * 1.5 + highlight * 0.4).clamp(0.25, 0.7).toDouble();
    return CameraLightingAssessment(
      condition: CameraLightingCondition.backlit,
      sample: sample,
      suggestedExposureEv: ev,
      guidance:
          'A bright window or sun is behind the person. Turn away from it, move it to the side, or tap the face guide to meter there.',
    );
  }

  if (center > 0.78 || highlight > 0.24) {
    final ev = -((center - 0.68) * 1.5 + highlight).clamp(0.25, 0.7);
    return CameraLightingAssessment(
      condition: CameraLightingCondition.harshLight,
      sample: sample,
      suggestedExposureEv: ev.toDouble(),
      guidance:
          'Direct light is clipping visible detail. Step into open shade or turn so sunlight reaches the face from the side.',
    );
  }

  return CameraLightingAssessment(
    condition: CameraLightingCondition.balanced,
    sample: sample,
    suggestedExposureEv: 0,
    guidance:
        'Light is balanced around the person. Texture and visible skin-tone detail can be captured without a filter.',
  );
}

CameraLightingAssessment assessCameraImage(
  CameraImage image, {
  PersonMeteringRegion? personRegion,
}) {
  if (image.planes.isEmpty || image.width <= 0 || image.height <= 0) {
    return CameraLightingAssessment.measuring;
  }

  final all = <double>[];
  final center = <double>[];
  final person = <double>[];
  final stepX = (image.width / 64).floor().clamp(1, image.width).toInt();
  final stepY = (image.height / 64).floor().clamp(1, image.height).toInt();

  for (var y = 0; y < image.height; y += stepY) {
    for (var x = 0; x < image.width; x += stepX) {
      final luma = _readLuma(image, x, y);
      if (luma == null) continue;
      all.add(luma);
      final normalizedX = x / image.width;
      final normalizedY = y / image.height;
      if (normalizedX >= 0.25 &&
          normalizedX <= 0.75 &&
          normalizedY >= 0.20 &&
          normalizedY <= 0.80) {
        center.add(luma);
      }
      if (personRegion?.contains(normalizedX, normalizedY) ?? false) {
        person.add(luma);
      }
    }
  }

  if (all.isEmpty) return CameraLightingAssessment.measuring;
  all.sort();
  final average = _average(all);
  final centerAverage = center.isEmpty ? average : _average(center);
  final shadow = all.where((value) => value < 0.16).length / all.length;
  final highlight = all.where((value) => value > 0.92).length / all.length;
  final low = all[(all.length * 0.10).floor().clamp(0, all.length - 1).toInt()];
  final high =
      all[(all.length * 0.90).floor().clamp(0, all.length - 1).toInt()];
  person.sort();
  final personAverage = person.isEmpty ? null : _average(person);
  final personShadow = person.isEmpty
      ? null
      : person.where((value) => value < 0.16).length / person.length;
  final personHighlight = person.isEmpty
      ? null
      : person.where((value) => value > 0.92).length / person.length;
  final personContrast = person.isEmpty
      ? null
      : person[(person.length * 0.90).floor().clamp(0, person.length - 1)] -
            person[(person.length * 0.10).floor().clamp(0, person.length - 1)];

  return assessLightingSample(
    LightingSample(
      averageLuma: average,
      centerLuma: centerAverage,
      shadowFraction: shadow,
      highlightFraction: highlight,
      contrast: high - low,
      personRegion: person.isEmpty ? null : personRegion,
      personLuma: personAverage,
      personShadowFraction: personShadow,
      personHighlightFraction: personHighlight,
      personContrast: personContrast,
    ),
  );
}

double? _readLuma(CameraImage image, int x, int y) {
  final plane = image.planes.first;
  if (image.format.group == ImageFormatGroup.bgra8888) {
    final pixelStride = plane.bytesPerPixel ?? 4;
    final index = y * plane.bytesPerRow + x * pixelStride;
    if (index < 0 || index + 2 >= plane.bytes.length) return null;
    final blue = plane.bytes[index].toDouble();
    final green = plane.bytes[index + 1].toDouble();
    final red = plane.bytes[index + 2].toDouble();
    return (0.0722 * blue + 0.7152 * green + 0.2126 * red) / 255;
  }

  final pixelStride = plane.bytesPerPixel ?? 1;
  final index = y * plane.bytesPerRow + x * pixelStride;
  if (index < 0 || index >= plane.bytes.length) return null;
  return plane.bytes[index] / 255;
}

double _average(List<double> values) =>
    values.fold<double>(0, (sum, value) => sum + value) / values.length;
