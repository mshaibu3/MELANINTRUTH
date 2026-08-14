import 'package:flutter_test/flutter_test.dart';
import 'package:melanintruth_mobile/src/lighting.dart';

LightingSample _sample({
  required double average,
  required double center,
  double shadows = 0.10,
  double highlights = 0.05,
  double contrast = 0.45,
  PersonMeteringRegion? personRegion,
  double? personLuma,
  double? personShadows,
  double? personHighlights,
  double? personContrast,
  double? sceneP10,
  double? sceneP50,
  double? sceneP90,
  double? sceneP98,
  double? personP10,
  double? personP50,
  double? personP90,
  double? personP98,
}) => LightingSample(
  averageLuma: average,
  centerLuma: center,
  shadowFraction: shadows,
  highlightFraction: highlights,
  contrast: contrast,
  personRegion: personRegion,
  personLuma: personLuma,
  personShadowFraction: personShadows,
  personHighlightFraction: personHighlights,
  personContrast: personContrast,
  sceneP10: sceneP10,
  sceneP50: sceneP50,
  sceneP90: sceneP90,
  sceneP98: sceneP98,
  personP10: personP10,
  personP50: personP50,
  personP90: personP90,
  personP98: personP98,
);

const _person = PersonMeteringRegion(
  left: 0.30,
  top: 0.20,
  right: 0.62,
  bottom: 0.72,
  confidence: 0.92,
  source: PersonRegionSource.face,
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

  test('separates a detailed dark person from a black chair', () {
    final result = assessLightingSample(
      _sample(
        average: 0.44,
        center: 0.12,
        shadows: 0.48,
        highlights: 0.04,
        personRegion: _person,
        personLuma: 0.19,
        personShadows: 0.36,
        personHighlights: 0.01,
        personContrast: 0.23,
      ),
    );

    expect(result.condition, CameraLightingCondition.balanced);
    expect(result.sample.personDetected, isTrue);
    expect(result.guidance, contains('separated from nearby objects'));
    expect(result.suggestedExposureEv, 0);
  });

  test('raises exposure only when person-region detail is being lost', () {
    final result = assessLightingSample(
      _sample(
        average: 0.34,
        center: 0.10,
        shadows: 0.52,
        personRegion: _person,
        personLuma: 0.09,
        personShadows: 0.82,
        personHighlights: 0,
        personContrast: 0.07,
      ),
    );

    expect(result.condition, CameraLightingCondition.lowLight);
    expect(result.guidance, contains('dark objects'));
    expect(result.suggestedExposureEv, inInclusiveRange(0.25, 0.8));
  });

  test('detects a bright screen behind a located person', () {
    final result = assessLightingSample(
      _sample(
        average: 0.64,
        center: 0.25,
        highlights: 0.24,
        personRegion: _person,
        personLuma: 0.24,
        personShadows: 0.40,
        personHighlights: 0.01,
        personContrast: 0.20,
      ),
    );

    expect(result.condition, CameraLightingCondition.backlit);
    expect(result.guidance, contains('bright screen'));
  });

  test('protects person highlights in direct sunlight', () {
    final result = assessLightingSample(
      _sample(
        average: 0.71,
        center: 0.66,
        highlights: 0.20,
        personRegion: _person,
        personLuma: 0.62,
        personShadows: 0.08,
        personHighlights: 0.22,
        personContrast: 0.55,
        personP10: 0.24,
        personP50: 0.62,
        personP90: 0.91,
        personP98: 0.99,
      ),
    );

    expect(result.condition, CameraLightingCondition.harshLight);
    expect(result.environment, CameraLightEnvironment.directSun);
    expect(result.suggestedExposureEv, lessThan(0));
    expect(result.guidance, contains('Highlight protection'));
  });

  test('recognises mixed sunlight and deep facial shadow', () {
    final result = assessLightingSample(
      _sample(
        average: 0.58,
        center: 0.44,
        highlights: 0.14,
        personRegion: _person,
        personLuma: 0.41,
        personShadows: 0.32,
        personHighlights: 0.18,
        personContrast: 0.86,
        personP10: 0.05,
        personP50: 0.38,
        personP90: 0.91,
        personP98: 0.99,
      ),
    );

    expect(result.condition, CameraLightingCondition.harshLight);
    expect(result.environment, CameraLightEnvironment.mixedSunAndShade);
    expect(result.suggestedExposureEv, lessThan(0));
  });

  test(
    'accepts detailed melanin-rich skin in open shade without lifting it',
    () {
      final result = assessLightingSample(
        _sample(
          average: 0.37,
          center: 0.26,
          shadows: 0.34,
          highlights: 0.02,
          personRegion: _person,
          personLuma: 0.27,
          personShadows: 0.38,
          personHighlights: 0.01,
          personContrast: 0.36,
          personP10: 0.11,
          personP50: 0.26,
          personP90: 0.47,
          personP98: 0.59,
        ),
      );

      expect(result.condition, CameraLightingCondition.balanced);
      expect(result.environment, CameraLightEnvironment.openShade);
      expect(result.suggestedExposureEv, 0);
      expect(result.guidance, contains('middle grey'));
    },
  );

  test('dark room compensation requires evidence of lost person detail', () {
    final result = assessLightingSample(
      _sample(
        average: 0.14,
        center: 0.08,
        shadows: 0.81,
        personRegion: _person,
        personLuma: 0.075,
        personShadows: 0.88,
        personHighlights: 0,
        personContrast: 0.06,
        personP10: 0.01,
        personP50: 0.07,
        personP90: 0.12,
        personP98: 0.16,
      ),
    );

    expect(result.condition, CameraLightingCondition.lowLight);
    expect(result.environment, CameraLightEnvironment.darkRoom);
    expect(result.suggestedExposureEv, inInclusiveRange(0.25, 0.8));
  });
}
