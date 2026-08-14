import 'package:flutter_test/flutter_test.dart';
import 'package:melanintruth_mobile/src/lighting.dart';

LightingSample _sample({
  required double average,
  required double center,
  double shadows = 0.10,
  double highlights = 0.05,
  double contrast = 0.45,
}) => LightingSample(
  averageLuma: average,
  centerLuma: center,
  shadowFraction: shadows,
  highlightFraction: highlights,
  contrast: contrast,
);

void main() {
  test('accepts balanced centre-weighted lighting without compensation', () {
    final result = assessLightingSample(_sample(average: 0.51, center: 0.47));

    expect(result.condition, CameraLightingCondition.balanced);
    expect(result.captureReady, isTrue);
    expect(result.suggestedExposureEv, 0);
  });

  test('raises sensor exposure in low light without changing pixels', () {
    final result = assessLightingSample(
      _sample(average: 0.17, center: 0.13, shadows: 0.78),
    );

    expect(result.condition, CameraLightingCondition.lowLight);
    expect(result.suggestedExposureEv, inInclusiveRange(0.25, 0.8));
    expect(result.guidance, contains('soft neutral light'));
  });

  test('detects a dark centre against a bright backlight', () {
    final result = assessLightingSample(
      _sample(
        average: 0.62,
        center: 0.29,
        highlights: 0.23,
        shadows: 0.22,
        contrast: 0.82,
      ),
    );

    expect(result.condition, CameraLightingCondition.backlit);
    expect(result.suggestedExposureEv, greaterThan(0));
    expect(result.guidance, contains('behind the person'));
  });

  test('reduces exposure when direct light clips visible detail', () {
    final result = assessLightingSample(
      _sample(average: 0.82, center: 0.84, highlights: 0.31, shadows: 0.02),
    );

    expect(result.condition, CameraLightingCondition.harshLight);
    expect(result.suggestedExposureEv, lessThan(0));
    expect(result.guidance, contains('Direct light'));
  });

  test('exposure recommendations stay within conservative bounds', () {
    final dark = assessLightingSample(
      _sample(average: 0.01, center: 0, shadows: 1),
    );
    final bright = assessLightingSample(
      _sample(average: 1, center: 1, highlights: 1, shadows: 0),
    );

    expect(dark.suggestedExposureEv, lessThanOrEqualTo(0.8));
    expect(bright.suggestedExposureEv, greaterThanOrEqualTo(-0.7));
  });

  test('does not brighten deep centre tones when the scene has light', () {
    final result = assessLightingSample(
      _sample(average: 0.42, center: 0.19, shadows: 0.30, highlights: 0.04),
    );

    expect(result.condition, CameraLightingCondition.balanced);
    expect(result.suggestedExposureEv, 0);
  });
}
